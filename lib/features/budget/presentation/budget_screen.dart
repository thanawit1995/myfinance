import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/daos/budgets_dao.dart';
import '../../../../core/database/daos/projects_dao.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/vault_theme.dart';
import '../../../../core/widgets/adaptive_form_modal.dart';
import '../../../../core/widgets/budget_progress_bar.dart';
import '../../../../core/widgets/category_color_helper.dart';
import '../../../../core/widgets/category_name_helper.dart';
import '../../../../l10n/app_localizations.dart';
import '../../categories/presentation/categories_screen.dart';
import '../../categories/presentation/category_form_dialog.dart';
import '../../transactions/presentation/transaction_list_screen.dart';
import '../data/special_project_mode_provider.dart';

class BudgetScreen extends ConsumerStatefulWidget {
  const BudgetScreen({super.key});

  @override
  ConsumerState<BudgetScreen> createState() => _BudgetScreenState();
}

class _BudgetScreenState extends ConsumerState<BudgetScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accentColor = VaultTheme.accent(context);
    final l10n = AppLocalizations.of(context);
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final isDark = VaultTheme.isDark(context);

    return Scaffold(
      backgroundColor: VaultTheme.background(context),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 12, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Container(
                          height: 36,
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            color: VaultTheme.surface(context),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: VaultTheme.border(context).withValues(alpha: isDark ? 0.65 : 0.8),
                              width: 0.75,
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(16),
                                  onTap: () {
                                    _tabController.animateTo(0);
                                    setState(() {});
                                  },
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 150),
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: _tabController.index == 0
                                          ? accentColor.withValues(alpha: isDark ? 0.22 : 0.14)
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    child: Text(
                                      l10n?.monthlyBudgetTab ?? (isThai ? 'งบประมาณรายเดือน' : 'Monthly Budget'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: VaultTheme.fontFamily,
                                        fontSize: 12,
                                        fontWeight: _tabController.index == 0
                                            ? FontWeight.w700
                                            : FontWeight.normal,
                                        color: _tabController.index == 0
                                            ? accentColor
                                            : VaultTheme.secondaryText(context),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(16),
                                  onTap: () {
                                    _tabController.animateTo(1);
                                    setState(() {});
                                  },
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 150),
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: _tabController.index == 1
                                          ? accentColor.withValues(alpha: isDark ? 0.22 : 0.14)
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    child: Text(
                                      l10n?.specialProjectsTab ?? (isThai ? 'โครงการพิเศษ' : 'Projects'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: VaultTheme.fontFamily,
                                        fontSize: 12,
                                        fontWeight: _tabController.index == 1
                                            ? FontWeight.w700
                                            : FontWeight.normal,
                                        color: _tabController.index == 1
                                            ? accentColor
                                            : VaultTheme.secondaryText(context),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      if (_tabController.index == 0) ...[
                        IconButton(
                          icon: Icon(
                            Icons.filter_alt_off_outlined,
                            size: 20,
                            color: VaultTheme.secondaryText(context),
                          ),
                          tooltip: l10n?.budgetManageExcludedButton ?? (isThai ? 'หมวดที่ละเว้น' : 'Excluded'),
                          visualDensity: VisualDensity.compact,
                          onPressed: () => _showExcludedCategoriesModal(context),
                        ),
                        IconButton(
                          icon: Icon(
                            Icons.category_outlined,
                            size: 20,
                            color: VaultTheme.secondaryText(context),
                          ),
                          tooltip: l10n?.manageCategories ?? 'จัดการหมวดหมู่',
                          visualDensity: VisualDensity.compact,
                          onPressed: () async {
                            await Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => const CategoriesScreen()),
                            );
                            if (mounted) setState(() {});
                          },
                        ),
                      ],
                      IconButton.filledTonal(
                        icon: const Icon(Icons.add, size: 18),
                        tooltip: _tabController.index == 0
                            ? (l10n?.budgetSetCategoryAction ?? (isThai ? 'ตั้งงบหมวดหมู่' : 'Set Category Budget'))
                            : (l10n?.budgetNewProjectAction ?? (isThai ? 'สร้างโครงการใหม่' : 'New Project')),
                        visualDensity: VisualDensity.compact,
                        onPressed: () {
                          if (_tabController.index == 0) {
                            _showAddBudgetDialog(context);
                          } else {
                            _showProjectFormDialog(context);
                          }
                        },
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      _buildMonthlyBudgetsTab(context),
                      _buildProjectsTab(context),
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

  Widget _buildMonthlyBudgetsTab(BuildContext context) {
    final bgDao = ref.watch(budgetsDaoProvider);
    ref.watch(transactionsVersionProvider);
    final now = DateTime.now();
    final isLumi = VaultTheme.isLumi(context);
    final isDark = VaultTheme.isDark(context);
    final ext = VaultTheme.extension(context);
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final l10n = AppLocalizations.of(context);

    return FutureBuilder<MonthlyBudgetOverview>(
      future: bgDao.getMonthlyBudgetOverview(now.year, now.month),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          return Center(
            child: Text(
              'เกิดข้อผิดพลาด: ${snapshot.error}',
              style: TextStyle(color: VaultTheme.negative(context)),
            ),
          );
        }

        final overview = snapshot.data;
        if (overview == null ||
            (overview.budgetedCategories.isEmpty &&
                overview.unbudgetedCategories.isEmpty &&
                overview.excludedCategories.isEmpty)) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.pie_chart_outline, size: 60, color: VaultTheme.mutedText(context)),
                  const SizedBox(height: 14),
                  Text(
                    l10n?.budgetEmptyCategories ??
                        (isThai ? 'ยังไม่ได้ตั้งงบประมาณสำหรับหมวดหมู่ใดๆ' : 'No category budgets set yet'),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: VaultTheme.secondaryText(context), fontSize: 15),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    alignment: WrapAlignment.center,
                    children: [
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: VaultTheme.accent(context),
                        ),
                        icon: const Icon(Icons.add),
                        label: Text(
                          l10n?.budgetSetCategoryAction ??
                              (isThai ? 'ตั้งงบประมาณหมวดหมู่' : 'Set Category Budget'),
                        ),
                        onPressed: () => _showAddBudgetDialog(context),
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
                        label: Text(
                          l10n?.budgetManageExcludedButton ?? (isThai ? 'หมวดที่ละเว้น' : 'Excluded'),
                        ),
                        onPressed: () => _showExcludedCategoriesModal(context),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        }

        final budgets = overview.budgetedCategories;
        final unbudgeted = overview.unbudgetedCategories;
        final excluded = overview.excludedCategories;
        final totalLimit = overview.totalBudgetLimitSatang;
        final totalSpent = overview.totalCountedSpentSatang;
        final totalRemaining = overview.remainingBudgetSatang;
        final isTotalOver = totalRemaining < 0;
        final summaryHeadingColor = isLumi
            ? (isDark ? const Color(0xFFFFB4D1) : const Color(0xFF8A3052))
            : VaultTheme.secondaryText(context);
        final hairlineColor = VaultTheme.border(context).withValues(alpha: isDark ? 0.45 : 0.65);

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
          children: [
            // Compact Summary Block
            Container(
              decoration: BoxDecoration(
                gradient: isLumi ? ext?.masterBudgetGradient : null,
                color: isLumi ? null : VaultTheme.surface(context),
                borderRadius: BorderRadius.circular(isLumi ? 18 : 14),
                border: Border.all(
                  color: isLumi
                      ? const Color(0xFFFF5C9D).withValues(alpha: isDark ? 0.35 : 0.25)
                      : VaultTheme.border(context),
                  width: 0.75,
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          isLumi
                              ? (l10n?.summaryBudgetNonRollover ?? 'สรุปงบประมาณรวมเดือนนี้')
                              : 'SUMMARY BUDGET',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: VaultTheme.fontFamily,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            letterSpacing: isLumi ? 0.2 : 1.1,
                            color: summaryHeadingColor,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${l10n?.totalBudgetLabel ?? (isThai ? 'งบรวม' : 'Total')} ${Money(totalLimit).format(symbol: '฿')}',
                        style: VaultTheme.tabular(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: VaultTheme.secondaryText(context),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      isTotalOver
                          ? '${l10n?.budgetOverByLabel ?? (isThai ? 'เกินงบ' : 'Over by')} ${Money(totalRemaining.abs()).format(symbol: '฿')}'
                          : '${l10n?.leftBudget ?? (isThai ? 'เหลือ' : 'Left')} ${Money(totalRemaining).format(symbol: '฿')}',
                      style: VaultTheme.tabular(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: isTotalOver ? VaultTheme.negative(context) : VaultTheme.primaryText(context),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  BudgetProgressBar(
                    spentSatang: totalSpent,
                    limitSatang: totalLimit,
                    height: 10,
                    badgeFontSize: 11.5,
                  ),
                  if (overview.totalExcludedSpentSatang > 0 || overview.excludedCategoryCount > 0) ...[
                    const SizedBox(height: 10),
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => _showExcludedCategoriesModal(context),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          children: [
                            Icon(
                              Icons.filter_alt_off_outlined,
                              size: 13.5,
                              color: VaultTheme.secondaryText(context),
                            ),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                overview.totalExcludedSpentSatang > 0
                                    ? (l10n?.budgetExcludedSummary(
                                            Money(overview.totalExcludedSpentSatang).format(symbol: '฿')) ??
                                        (isThai
                                            ? 'ไม่รวมรายการคงที่/โครงการ ${Money(overview.totalExcludedSpentSatang).format(symbol: '฿')}'
                                            : 'Excl. fixed/projects ${Money(overview.totalExcludedSpentSatang).format(symbol: '฿')}'))
                                    : (l10n?.budgetExcludedCountBadge(overview.excludedCategoryCount) ??
                                        (isThai
                                            ? 'ละเว้น ${overview.excludedCategoryCount} หมวด'
                                            : '${overview.excludedCategoryCount} excluded')),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: VaultTheme.fontFamily,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: VaultTheme.secondaryText(context),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: VaultTheme.accent(context).withValues(alpha: isDark ? 0.2 : 0.12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                l10n?.budgetExcludedCountBadge(overview.excludedCategoryCount) ??
                                    (isThai
                                        ? 'ละเว้น ${overview.excludedCategoryCount} หมวด'
                                        : '${overview.excludedCategoryCount} excluded'),
                                style: TextStyle(
                                  fontFamily: VaultTheme.fontFamily,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: VaultTheme.accent(context),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),

            if (budgets.isNotEmpty) ...[
              const SizedBox(height: 18),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n?.budgetByCategory ?? (isThai ? 'งบประมาณแยกตามหมวดหมู่' : 'Budget by Category'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: VaultTheme.fontFamily,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: VaultTheme.primaryText(context),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      l10n?.budgetTapRowHint ?? (isThai ? 'แตะหมวดเพื่อดูรายการ' : 'Tap row for transactions'),
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 11.5,
                        color: VaultTheme.secondaryText(context),
                      ),
                    ),
                  ],
                ),
              ),
              Divider(height: 6, thickness: 0.7, color: hairlineColor),
              ...List.generate(budgets.length, (idx) {
                final b = budgets[idx];
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildBudgetTile(context, b),
                    if (idx < budgets.length - 1)
                      Divider(
                        height: 1,
                        thickness: 0.6,
                        indent: 46,
                        color: hairlineColor,
                      ),
                  ],
                );
              }),
            ],

            if (unbudgeted.isNotEmpty) ...[
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n?.budgetUnbudgetedSectionTitle ??
                            (isThai ? 'หมวดอื่นๆ ที่ยังไม่ตั้งงบ' : 'Other Unbudgeted Categories'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: VaultTheme.fontFamily,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: VaultTheme.primaryText(context),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      l10n?.budgetUnbudgetedSectionHint ??
                          (isThai ? 'นับรวมในงบเดือนนี้' : 'Counted in monthly budget'),
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: VaultTheme.secondaryText(context),
                      ),
                    ),
                  ],
                ),
              ),
              Divider(height: 6, thickness: 0.7, color: hairlineColor),
              ...List.generate(unbudgeted.length, (idx) {
                final item = unbudgeted[idx];
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildUnbudgetedTile(context, item),
                    if (idx < unbudgeted.length - 1)
                      Divider(
                        height: 1,
                        thickness: 0.6,
                        indent: 46,
                        color: hairlineColor,
                      ),
                  ],
                );
              }),
            ],

            if (excluded.isNotEmpty) ...[
              const SizedBox(height: 18),
              Theme(
                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  childrenPadding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                  title: Row(
                    children: [
                      Icon(
                        Icons.filter_alt_off_outlined,
                        size: 16,
                        color: VaultTheme.secondaryText(context),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          l10n?.budgetExcludedSectionTitle ??
                              (isThai
                                  ? 'รายการที่ละเว้นในเดือนนี้ (Fix Cost / โครงการ)'
                                  : 'Excluded This Month (Fix Cost / Projects)'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: VaultTheme.fontFamily,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: VaultTheme.secondaryText(context),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        Money(overview.totalExcludedSpentSatang).format(symbol: '฿'),
                        style: VaultTheme.tabular(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: VaultTheme.secondaryText(context),
                        ),
                      ),
                    ],
                  ),
                  children: [
                    Divider(height: 1, thickness: 0.6, color: hairlineColor),
                    ...List.generate(excluded.length, (idx) {
                      final ex = excluded[idx];
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _buildExcludedTile(context, ex),
                          if (idx < excluded.length - 1)
                            Divider(
                              height: 1,
                              thickness: 0.6,
                              indent: 46,
                              color: hairlineColor,
                            ),
                        ],
                      );
                    }),
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildUnbudgetedTile(BuildContext context, UnbudgetedCategorySpend item) {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final l10n = AppLocalizations.of(context);
    final categoryColor = item.categoryId != null
        ? CategoryColorHelper.getColor(
            item.color,
            categoryName: item.categoryNameTh,
            iconName: item.icon,
          )
        : VaultTheme.secondaryText(context);
    final displayName = isThai
        ? (item.categoryNameTh.isNotEmpty
            ? item.categoryNameTh
            : (l10n?.budgetUncategorizedLabel ?? 'ไม่ระบุหมวดหมู่'))
        : (item.categoryNameEn.isNotEmpty
            ? item.categoryNameEn
            : (l10n?.budgetUncategorizedLabel ?? 'Uncategorized'));

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: item.categoryId == null
            ? null
            : () {
                final now = DateTime.now();
                final firstDay = DateTime(now.year, now.month, 1);
                final lastDay = DateTime(now.year, now.month + 1, 0, 23, 59, 59);
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => TransactionListScreen(
                      initialCategoryId: item.categoryId,
                      initialTransactionType: 'expense',
                      initialDateRange: DateTimeRange(start: firstDay, end: lastDay),
                      title: displayName,
                    ),
                  ),
                );
              },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
          child: Row(
            children: [
              CategoryColorHelper.buildCategorySquircleBadge(
                context,
                icon: item.icon ?? 'more_horiz',
                color: categoryColor,
                size: 34,
                iconSize: 18,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5,
                        color: VaultTheme.primaryText(context),
                      ),
                    ),
                    Text(
                      isThai
                          ? '${item.transactionCount} รายการ'
                          : '${item.transactionCount} transactions',
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 11,
                        color: VaultTheme.secondaryText(context),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                Money(item.spentSatang).format(symbol: '฿'),
                style: VaultTheme.tabular(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: VaultTheme.primaryText(context),
                ),
              ),
              if (item.categoryId != null) ...[
                const SizedBox(width: 8),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    minimumSize: const Size(0, 30),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    side: BorderSide(
                      color: VaultTheme.accent(context).withValues(alpha: 0.55),
                    ),
                    foregroundColor: VaultTheme.accent(context),
                  ),
                  onPressed: () => _showAddBudgetDialog(
                    context,
                    preselectedCategoryId: item.categoryId,
                  ),
                  child: Text(
                    l10n?.budgetQuickSetAction ?? (isThai ? 'ตั้งงบ' : 'Set Budget'),
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildExcludedTile(BuildContext context, ExcludedCategorySpend ex) {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final l10n = AppLocalizations.of(context);
    final isDark = VaultTheme.isDark(context);
    final categoryColor = ex.isSpecialProject
        ? (isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706))
        : CategoryColorHelper.getColor(
            ex.color,
            categoryName: ex.categoryNameTh,
            iconName: ex.icon,
          );
    final displayName = ex.isSpecialProject
        ? (l10n?.budgetSpecialProjectItemsLabel ??
            (isThai ? 'รายการโครงการพิเศษ' : 'Special Project Expenses'))
        : (isThai
            ? ex.categoryNameTh
            : (ex.categoryNameEn.isNotEmpty ? ex.categoryNameEn : ex.categoryNameTh));

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: ex.isSpecialProject || ex.categoryId == null
            ? () => _tabController.animateTo(1)
            : () {
                final now = DateTime.now();
                final firstDay = DateTime(now.year, now.month, 1);
                final lastDay = DateTime(now.year, now.month + 1, 0, 23, 59, 59);
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => TransactionListScreen(
                      initialCategoryId: ex.categoryId,
                      initialTransactionType: 'expense',
                      initialDateRange: DateTimeRange(start: firstDay, end: lastDay),
                      title: displayName,
                    ),
                  ),
                );
              },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
          child: Row(
            children: [
              CategoryColorHelper.buildCategorySquircleBadge(
                context,
                icon: ex.icon ?? 'filter_alt_off',
                color: categoryColor,
                size: 32,
                iconSize: 17,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                        color: VaultTheme.primaryText(context),
                      ),
                    ),
                    Text(
                      isThai
                          ? '${ex.transactionCount} รายการ'
                          : '${ex.transactionCount} transactions',
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 11,
                        color: VaultTheme.secondaryText(context),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                Money(ex.spentSatang).format(symbol: '฿'),
                style: VaultTheme.tabular(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: VaultTheme.secondaryText(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBudgetTile(BuildContext context, CategoryBudgetStatus b) {
    final isLumi = VaultTheme.isLumi(context);
    final isDark = VaultTheme.isDark(context);
    final l10n = AppLocalizations.of(context);
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    Color progressColor = VaultTheme.positive(context);
    String statusText = l10n?.budgetStatusNormal ?? (isThai ? 'ปกติ' : 'Normal');

    if (b.isExceeded) {
      progressColor = VaultTheme.negative(context);
      statusText = l10n?.budgetStatusExceeded ?? (isThai ? 'เกินงบแล้ว!' : 'Over Budget!');
    } else if (b.isWarning) {
      progressColor = isDark ? const Color(0xFFFBBF24) : Colors.orange.shade800;
      statusText = l10n?.budgetStatusWarning ?? (isThai ? 'ใกล้เต็มงบ (≥ 80%)' : 'Near Limit (≥ 80%)');
    } else if (isLumi) {
      progressColor = isDark ? const Color(0xFFFF7DB0) : const Color(0xFFFF5C9D);
    }

    final categoryColor = CategoryColorHelper.getColor(
      b.color,
      categoryName: b.categoryNameTh,
      iconName: b.icon,
    );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () {
          final now = DateTime.now();
          final firstDay = DateTime(now.year, now.month, 1);
          final lastDay = DateTime(now.year, now.month + 1, 0, 23, 59, 59);
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => TransactionListScreen(
                initialCategoryId: b.categoryId,
                initialTransactionType: 'expense',
                initialDateRange: DateTimeRange(start: firstDay, end: lastDay),
                title: b.localizedName(context),
              ),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 11),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Row 1: Category Icon + Name + Status Badge + Edit Button
              Row(
                children: [
                  CategoryColorHelper.buildCategorySquircleBadge(
                    context,
                    icon: b.icon,
                    color: categoryColor,
                    size: 34,
                    iconSize: 18,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      b.localizedName(context),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                        color: VaultTheme.primaryText(context),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: progressColor.withValues(alpha: isDark ? 0.2 : 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      statusText,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: progressColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 2),
                  IconButton(
                    icon: Icon(Icons.edit_outlined, size: 17, color: VaultTheme.secondaryText(context)),
                    tooltip: l10n?.budgetEditLimitTooltip ?? (isThai ? 'แก้ไขงบ' : 'Edit budget'),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                    onPressed: () => _showEditBudgetDialog(context, b),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              // Row 2: Slim Progress Bar
              BudgetProgressBar(
                spentSatang: b.spentSatang,
                limitSatang: b.limitSatang,
                height: 8,
                badgeFontSize: 11,
              ),
              const SizedBox(height: 5),
              // Row 3: Concise Spent / Limit & Remaining
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${l10n?.spentLabel ?? (isThai ? 'ใช้ไป' : 'Spent')} ${Money(b.spentSatang).format(symbol: '฿')} / ${Money(b.limitSatang).format(symbol: '฿')}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: VaultTheme.tabular(
                        fontSize: 11.5,
                        color: VaultTheme.secondaryText(context),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    b.remainingSatang >= 0
                        ? '${l10n?.leftBudget ?? (isThai ? 'เหลือ' : 'Left')} ${Money(b.remainingSatang).format(symbol: '฿')}'
                        : '${l10n?.budgetOverByLabel ?? (isThai ? 'เกินงบ' : 'Over by')} ${Money(b.remainingSatang.abs()).format(symbol: '฿')}',
                    style: VaultTheme.tabular(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: b.remainingSatang >= 0 ? VaultTheme.positive(context) : VaultTheme.negative(context),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProjectsTab(BuildContext context) {
    final projectsDao = ref.watch(projectsDaoProvider);
    final spState = ref.watch(specialProjectModeProvider);
    final isLumi = VaultTheme.isLumi(context);
    final isDark = VaultTheme.isDark(context);
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final l10n = AppLocalizations.of(context);
    final hairlineColor = VaultTheme.border(context).withValues(alpha: isDark ? 0.45 : 0.65);

    return FutureBuilder<List<ProjectStatus>>(
      future: projectsDao.getAllActiveProjectStatuses(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          return Center(
            child: Text(
              'เกิดข้อผิดพลาด: ${snapshot.error}',
              style: TextStyle(color: VaultTheme.negative(context)),
            ),
          );
        }

        final projectStatuses = snapshot.data ?? [];
        if (projectStatuses.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.folder_special_outlined, size: 60, color: VaultTheme.mutedText(context)),
                const SizedBox(height: 14),
                Text(
                  l10n?.budgetEmptyProjects ??
                      (isThai ? 'ยังไม่มีโครงการพิเศษที่กำลังดำเนินการ' : 'No active special projects yet'),
                  style: TextStyle(color: VaultTheme.secondaryText(context), fontSize: 15),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: VaultTheme.accent(context),
                  ),
                  icon: const Icon(Icons.add),
                  label: Text(l10n?.budgetNewProjectAction ?? (isThai ? 'สร้างโครงการใหม่' : 'New Project')),
                  onPressed: () => _showProjectFormDialog(context),
                ),
              ],
            ),
          );
        }

        final activeProjectIds = projectStatuses.map((e) => e.project.id).toSet();
        final resolvedActiveId = (spState.activeProjectId != null &&
                activeProjectIds.contains(spState.activeProjectId))
            ? spState.activeProjectId!
            : projectStatuses.first.project.id;
        final isModeActive = spState.isEnabled && activeProjectIds.contains(spState.activeProjectId);

        final modeBgColor = isModeActive
            ? (isDark ? const Color(0xFF332615) : const Color(0xFFFFF8E6))
            : VaultTheme.surface(context);
        final modeBorderColor = isModeActive
            ? const Color(0xFFF59E0B).withValues(alpha: isDark ? 0.5 : 0.6)
            : VaultTheme.border(context);
        final modeAccentColor = isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
          children: [
            // Special Project Mode Switch Card
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: modeBgColor,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: modeBorderColor, width: isModeActive ? 1.1 : 0.8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.folder_special_rounded,
                        size: 20,
                        color: isModeActive ? modeAccentColor : VaultTheme.accent(context),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n?.specialProjectModeTitle ??
                                  (isThai ? 'โหมดโครงการพิเศษ' : 'Special Project Mode'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: VaultTheme.primaryText(context),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              l10n?.specialProjectModeDescription ??
                                  (isThai
                                      ? 'เมื่อเปิด หน้าบันทึกด่วนจะผูกโครงการให้อัตโนมัติและเปลี่ยนสีให้เห็นชัดเจนจนกว่าคุณจะกดปิด'
                                      : 'Quick Add automatically links transactions to this project with a distinct UI until switched off'),
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontSize: 11.5,
                                color: VaultTheme.secondaryText(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Switch(
                        value: isModeActive,
                        activeThumbColor: modeAccentColor,
                        onChanged: (val) async {
                          final notifier = ref.read(specialProjectModeProvider.notifier);
                          if (val) {
                            await notifier.enable(resolvedActiveId);
                          } else {
                            await notifier.disable();
                          }
                        },
                      ),
                    ],
                  ),
                  if (isModeActive && projectStatuses.length > 1) ...[
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: resolvedActiveId,
                      isExpanded: true,
                      dropdownColor: VaultTheme.surface(context),
                      decoration: AdaptiveFormModalShell.inputDecoration(
                        context,
                        labelText: l10n?.specialProjectModeSwitchProject ??
                            (isThai ? 'สลับโครงการ' : 'Switch Project'),
                      ),
                      items: projectStatuses
                          .map(
                            (ps) => DropdownMenuItem<String>(
                              value: ps.project.id,
                              child: Text(
                                ps.project.name,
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
                          )
                          .toList(),
                      onChanged: (val) async {
                        if (val != null) {
                          await ref.read(specialProjectModeProvider.notifier).switchProject(val);
                        }
                      },
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),

            ...List.generate(projectStatuses.length, (index) {
              final ps = projectStatuses[index];
              final p = ps.project;
              final isThisProjectMode = isModeActive && spState.activeProjectId == p.id;

              Color progressColor = VaultTheme.positive(context);
              String statusText = l10n?.budgetStatusNormal ?? (isThai ? 'ปกติ' : 'Normal');
              if (ps.isOverBudget) {
                progressColor = VaultTheme.negative(context);
                statusText = l10n?.budgetStatusExceeded ?? (isThai ? 'เกินงบแล้ว!' : 'Over budget!');
              } else if (ps.percentUsed >= 0.8) {
                progressColor = isDark ? const Color(0xFFFBBF24) : Colors.orange.shade800;
                statusText = l10n?.budgetStatusWarning ?? (isThai ? 'ใกล้เต็มงบ (≥ 80%)' : 'Near limit (≥ 80%)');
              } else if (isLumi) {
                progressColor = isDark ? const Color(0xFFFF7DB0) : const Color(0xFFFF5C9D);
              }

              final periodStr =
                  '${p.startDate.day}/${p.startDate.month}/${p.startDate.year} - ${p.endDate.day}/${p.endDate.month}/${p.endDate.year}';
              final daysLeftStr = l10n?.budgetProjectDaysLeft(ps.daysLeft) ??
                  (isThai ? 'เหลือ ${ps.daysLeft} วัน' : '${ps.daysLeft} days left');

              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Theme(
                    data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      tilePadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                      childrenPadding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                      title: Row(
                        children: [
                          Expanded(
                            child: Text(
                              p.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                                color: VaultTheme.primaryText(context),
                              ),
                            ),
                          ),
                          if (isThisProjectMode) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: modeAccentColor.withValues(alpha: isDark ? 0.22 : 0.14),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                l10n?.specialProjectModeActiveBadge ??
                                    (isThai ? 'ใช้งานโหมดนี้อยู่' : 'Mode Active'),
                                style: TextStyle(
                                  fontFamily: VaultTheme.fontFamily,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: modeAccentColor,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: progressColor.withValues(alpha: isDark ? 0.2 : 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              statusText,
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: progressColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 4),
                          Text(
                            '$periodStr ($daysLeftStr)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              fontSize: 11.5,
                              color: VaultTheme.secondaryText(context),
                            ),
                          ),
                          if (p.description != null && p.description!.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              p.description!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontSize: 11.5,
                                color: VaultTheme.mutedText(context),
                              ),
                            ),
                          ],
                          const SizedBox(height: 8),
                          BudgetProgressBar(
                            spentSatang: ps.spentSatang,
                            limitSatang: p.targetBudgetSatang,
                            height: 8,
                            badgeFontSize: 11,
                          ),
                          const SizedBox(height: 5),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${l10n?.spentLabel ?? (isThai ? "ใช้ไป" : "Spent")} ${Money(ps.spentSatang).format(symbol: "฿")} / ${Money(p.targetBudgetSatang).format(symbol: "฿")}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: VaultTheme.tabular(
                                    fontSize: 11.5,
                                    color: VaultTheme.secondaryText(context),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                ps.remainingSatang >= 0
                                    ? '${l10n?.leftBudget ?? (isThai ? "เหลือ" : "Remaining")} ${Money(ps.remainingSatang).format(symbol: "฿")}'
                                    : '${l10n?.budgetOverByLabel ?? (isThai ? "เกินงบ" : "Over by")} ${Money(ps.remainingSatang.abs()).format(symbol: "฿")}',
                                style: VaultTheme.tabular(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: ps.remainingSatang >= 0
                                      ? VaultTheme.positive(context)
                                      : VaultTheme.negative(context),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      children: [
                        Divider(height: 12, thickness: 0.6, color: hairlineColor),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                isThai
                                    ? 'รายการใช้จ่ายในโครงการ (${ps.transactions.length})'
                                    : 'Project Transactions (${ps.transactions.length})',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: VaultTheme.fontFamily,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12.5,
                                  color: VaultTheme.primaryText(context),
                                ),
                              ),
                            ),
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                foregroundColor: isThisProjectMode ? modeAccentColor : VaultTheme.accent(context),
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                minimumSize: const Size(0, 32),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              icon: Icon(
                                isThisProjectMode ? Icons.toggle_on_rounded : Icons.toggle_off_outlined,
                                size: 20,
                              ),
                              label: Text(
                                isThisProjectMode
                                    ? (l10n?.specialProjectModeOffAction ?? (isThai ? 'ปิดโหมด' : 'Turn Off'))
                                    : (l10n?.specialProjectModeOnAction ?? (isThai ? 'เปิดโหมด' : 'Turn On')),
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                              ),
                              onPressed: () async {
                                final notifier = ref.read(specialProjectModeProvider.notifier);
                                if (isThisProjectMode) {
                                  await notifier.disable();
                                } else {
                                  await notifier.enable(p.id);
                                }
                              },
                            ),
                            IconButton(
                              icon: Icon(Icons.edit_outlined, size: 19, color: VaultTheme.secondaryText(context)),
                              tooltip: isThai ? 'แก้ไขโครงการ' : 'Edit project',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => _showProjectFormDialog(context, p),
                            ),
                            IconButton(
                              icon: Icon(Icons.delete_outline, size: 19, color: VaultTheme.negative(context)),
                              tooltip: isThai ? 'ลบโครงการ' : 'Delete project',
                              visualDensity: VisualDensity.compact,
                              onPressed: () async {
                                final confirm = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    title: Text(isThai ? 'ยืนยันลบโครงการ' : 'Confirm Delete Project'),
                                    content: Text(
                                      isThai
                                          ? 'คุณต้องการลบโครงการ "${p.name}" ใช่หรือไม่?'
                                          : 'Do you want to delete project "${p.name}"?',
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.of(ctx).pop(false),
                                        child: Text(isThai ? 'ยกเลิก' : 'Cancel'),
                                      ),
                                      FilledButton(
                                        style: FilledButton.styleFrom(backgroundColor: Colors.red),
                                        onPressed: () => Navigator.of(ctx).pop(true),
                                        child: Text(isThai ? 'ลบโครงการ' : 'Delete Project'),
                                      ),
                                    ],
                                  ),
                                );
                                if (confirm == true) {
                                  await ref.read(projectsDaoProvider).deleteProject(p.id);
                                  if (spState.activeProjectId == p.id) {
                                    await ref.read(specialProjectModeProvider.notifier).disable();
                                  }
                                  ref.read(transactionsVersionProvider.notifier).state++;
                                  if (mounted) setState(() {});
                                }
                              },
                            ),
                          ],
                        ),
                        if (ps.transactions.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: Text(
                              isThai
                                  ? 'ยังไม่มีรายการที่ผูกกับโครงการนี้\n(สามารถเลือกโครงการได้ในหน้า "บันทึกด่วน")'
                                  : 'No transactions linked to this project yet\n(Select project in Quick Add)',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: VaultTheme.mutedText(context), fontSize: 12),
                            ),
                          )
                        else
                          ...ps.transactions.map((tx) {
                            final isTxExpense = tx.transactionType == 'expense';
                            final amount = tx.amountThbSatang + tx.feeThbSatang;
                            final defaultTxTitle = isTxExpense
                                ? (isThai ? 'รายจ่ายโครงการ' : 'Project Expense')
                                : (isThai ? 'รายรับโครงการ' : 'Project Income');
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
                              child: Row(
                                children: [
                                  Icon(
                                    isTxExpense ? Icons.remove_circle_outline : Icons.add_circle_outline,
                                    color: isTxExpense ? VaultTheme.negative(context) : VaultTheme.positive(context),
                                    size: 18,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          tx.note ?? defaultTxTitle,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: VaultTheme.fontFamily,
                                            fontSize: 13,
                                            color: VaultTheme.primaryText(context),
                                          ),
                                        ),
                                        Text(
                                          '${tx.transactionDate.day}/${tx.transactionDate.month}/${tx.transactionDate.year}',
                                          style: TextStyle(
                                            fontFamily: VaultTheme.fontFamily,
                                            fontSize: 11,
                                            color: VaultTheme.secondaryText(context),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '${isTxExpense ? "-" : "+"}${Money(amount).format(symbol: "฿")}',
                                    style: VaultTheme.tabular(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                      color: isTxExpense ? VaultTheme.negative(context) : VaultTheme.positive(context),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                      ],
                    ),
                  ),
                  if (index < projectStatuses.length - 1)
                    Divider(height: 1, thickness: 0.7, color: hairlineColor),
                ],
              );
            }),
          ],
        );
      },
    );
  }

  Future<void> _showExcludedCategoriesModal(BuildContext context) async {
    final allExpenseCats = await ref.read(categoriesDaoProvider).getActiveCategories('expense');
    if (!context.mounted) return;

    final Map<String, bool> workingState = {
      for (final c in allExpenseCats) c.id: c.excludeFromBudget,
    };

    await showAdaptiveFormModal<void>(
      context: context,
      builder: (ctx, isBottomSheet) {
        final isThai = Localizations.localeOf(ctx).languageCode == 'th';
        final l10n = AppLocalizations.of(ctx);
        final primaryText = VaultTheme.primaryText(ctx);
        final secondaryText = VaultTheme.secondaryText(ctx);
        final isDark = VaultTheme.isDark(ctx);
        final hairlineColor = VaultTheme.border(ctx).withValues(alpha: isDark ? 0.45 : 0.65);

        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            return AdaptiveFormModalShell(
              isBottomSheet: isBottomSheet,
              title: l10n?.budgetManageExcludedTitle ??
                  (isThai ? 'ตั้งค่าหมวดหมู่ที่ละเว้น (Fix Cost)' : 'Excluded Categories (Fix Cost)'),
              leadingIcon: Icons.filter_alt_off_outlined,
              maxDialogWidth: 520,
              body: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l10n?.budgetManageExcludedSubtitle ??
                        (isThai
                            ? 'เลือกรายจ่ายคงที่ เช่น ค่าน้ำ ค่าไฟ ค่าภาษี ประกัน ที่ไม่ต้องการให้นับรวมในงบประมาณรายเดือน'
                            : 'Select fixed/annual expenses (utilities, tax, insurance) to exclude from monthly budget tracking'),
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 12.5,
                      color: secondaryText,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 360),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: allExpenseCats.length,
                      separatorBuilder: (_, _) => Divider(height: 1, thickness: 0.6, color: hairlineColor),
                      itemBuilder: (_, index) {
                        final cat = allExpenseCats[index];
                        final isExcluded = workingState[cat.id] ?? false;
                        final catColor = CategoryColorHelper.getColor(
                          cat.color,
                          categoryName: cat.nameTh,
                          iconName: cat.icon,
                        );
                        return SwitchListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                          secondary: CategoryColorHelper.buildCategorySquircleBadge(
                            dialogCtx,
                            icon: cat.icon,
                            color: catColor,
                            size: 34,
                            iconSize: 18,
                          ),
                          title: Text(
                            cat.localizedName(dialogCtx),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: primaryText,
                            ),
                          ),
                          value: isExcluded,
                          activeThumbColor: isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706),
                          onChanged: (val) => setDialogState(() => workingState[cat.id] = val),
                        );
                      },
                    ),
                  ),
                ],
              ),
              footer: AdaptiveFormFooter(
                cancelLabel: isThai ? 'ยกเลิก' : 'Cancel',
                submitLabel: isThai ? 'บันทึก' : 'Save',
                onCancel: () => Navigator.of(ctx).pop(),
                onSubmit: () async {
                  await ref.read(categoriesDaoProvider).bulkUpdateExcludeFromBudget(workingState);
                  ref.read(transactionsVersionProvider.notifier).state++;
                  if (ctx.mounted) Navigator.of(ctx).pop();
                  if (mounted) {
                    setState(() {});
                    ScaffoldMessenger.of(this.context).showSnackBar(
                      SnackBar(
                        content: Text(
                          l10n?.budgetSaveExclusionSuccess ??
                              (isThai
                                  ? 'บันทึกหมวดหมู่ที่ละเว้นเรียบร้อยแล้ว'
                                  : 'Updated excluded categories'),
                        ),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  }
                },
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _showAddBudgetDialog(BuildContext context, {String? preselectedCategoryId}) async {
    final allExpenseCats = await ref.read(categoriesDaoProvider).getActiveCategories('expense');
    final nonExcluded = allExpenseCats
        .where((c) => !c.excludeFromBudget || c.id == preselectedCategoryId)
        .toList();
    final categories = nonExcluded.isNotEmpty ? nonExcluded : allExpenseCats;
    String? selectedCatId = (preselectedCategoryId != null && categories.any((c) => c.id == preselectedCategoryId))
        ? preselectedCategoryId
        : (categories.isNotEmpty ? categories.first.id : null);
    final amountController = TextEditingController();

    if (!context.mounted) return;

    final result = await showAdaptiveFormModal<String>(
      context: context,
      builder: (ctx, isBottomSheet) {
        final isThai = Localizations.localeOf(ctx).languageCode == 'th';
        final primaryText = VaultTheme.primaryText(ctx);
        final surface = VaultTheme.surface(ctx);
        final accent = VaultTheme.accent(ctx);

        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            return AdaptiveFormModalShell(
              isBottomSheet: isBottomSheet,
              title: isThai ? 'ตั้งงบประมาณรายเดือน' : 'Set Monthly Budget',
              leadingIcon: Icons.pie_chart_outline_rounded,
              maxDialogWidth: 480,
              body: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          decoration: AdaptiveFormModalShell.inputDecoration(
                            dialogCtx,
                            labelText: isThai ? 'เลือกหมวดหมู่' : 'Select Category',
                          ),
                          isExpanded: true,
                          dropdownColor: surface,
                          style: TextStyle(
                            fontFamily: VaultTheme.fontFamily,
                            fontSize: 13.5,
                            color: primaryText,
                          ),
                          initialValue: selectedCatId,
                          items: categories
                              .map((c) => DropdownMenuItem(
                                    value: c.id,
                                    child: Row(
                                      children: [
                                        CategoryColorHelper.buildCategorySquircleBadge(
                                          dialogCtx,
                                          icon: c.icon,
                                          color: CategoryColorHelper.getColor(
                                            c.color,
                                            categoryName: c.nameTh,
                                            iconName: c.icon,
                                          ),
                                          size: 24,
                                          iconSize: 14,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            c.localizedName(dialogCtx),
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontFamily: VaultTheme.fontFamily,
                                              color: primaryText,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ))
                              .toList(),
                          onChanged: (val) => setDialogState(() => selectedCatId = val),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Tooltip(
                        message: isThai ? 'สร้างหมวดหมู่ใหม่' : 'New Category',
                        child: IconButton.filled(
                          style: IconButton.styleFrom(
                            backgroundColor: accent.withValues(alpha: 0.16),
                            foregroundColor: accent,
                          ),
                          icon: const Icon(Icons.add, size: 20),
                          onPressed: () => Navigator.of(ctx).pop('_create_new_category_'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: amountController,
                    autofocus: preselectedCategoryId != null,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
                    ],
                    style: VaultTheme.tabular(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: primaryText,
                    ),
                    decoration: AdaptiveFormModalShell.inputDecoration(
                      dialogCtx,
                      labelText: isThai ? 'จำนวนเงินงบประมาณ (บาท)' : 'Budget Amount (THB)',
                      hintText: '0.00',
                      prefixText: '฿ ',
                    ),
                  ),
                ],
              ),
              footer: AdaptiveFormFooter(
                cancelLabel: isThai ? 'ยกเลิก' : 'Cancel',
                submitLabel: isThai ? 'บันทึก' : 'Save',
                onCancel: () => Navigator.of(ctx).pop(),
                onSubmit: () async {
                  final money = Money.tryParse(amountController.text.trim().replaceAll(',', ''));
                  if (money != null && money.satang > 0 && selectedCatId != null) {
                    await ref.read(budgetsDaoProvider).setBudget(
                          categoryId: selectedCatId!,
                          limitSatang: money.satang,
                        );
                    ref.read(transactionsVersionProvider.notifier).state++;
                    if (ctx.mounted) Navigator.of(ctx).pop('saved');
                    if (mounted) setState(() {});
                  }
                },
              ),
            );
          },
        );
      },
    );

    if (result == '_create_new_category_' && context.mounted) {
      final newCat = await CategoryFormDialog.show(context, initialType: 'expense');
      if (newCat != null && context.mounted) {
        await _showAddBudgetDialog(context, preselectedCategoryId: newCat.id);
      }
    }
  }

  Future<void> _showEditBudgetDialog(BuildContext context, CategoryBudgetStatus b) async {
    final initialAmount = b.limitSatang % 100 == 0
        ? '${b.limitSatang ~/ 100}'
        : Money(b.limitSatang).toDecimal.toString();
    final amountController = TextEditingController(text: initialAmount);
    final catName = b.localizedName(context);

    await showAdaptiveFormModal<void>(
      context: context,
      builder: (ctx, isBottomSheet) {
        final isThai = Localizations.localeOf(ctx).languageCode == 'th';
        final primaryText = VaultTheme.primaryText(ctx);
        final secondaryText = VaultTheme.secondaryText(ctx);
        final isDark = VaultTheme.isDark(ctx);

        return AdaptiveFormModalShell(
          isBottomSheet: isBottomSheet,
          title: isThai ? 'แก้ไขงบประมาณ: $catName' : 'Edit Budget: $catName',
          leadingIcon: Icons.tune_rounded,
          maxDialogWidth: 460,
          body: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: VaultTheme.surfaceSubtle(ctx).withValues(alpha: isDark ? 0.45 : 0.6),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        isThai ? 'ใช้ไปแล้วในเดือนนี้' : 'Spent this month',
                        style: TextStyle(
                          fontFamily: VaultTheme.fontFamily,
                          fontSize: 12.5,
                          color: secondaryText,
                        ),
                      ),
                    ),
                    Text(
                      Money(b.spentSatang).format(symbol: '฿'),
                      style: VaultTheme.tabular(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: primaryText,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: amountController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
                ],
                autofocus: true,
                style: VaultTheme.tabular(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: primaryText,
                ),
                decoration: AdaptiveFormModalShell.inputDecoration(
                  ctx,
                  labelText: isThai ? 'งบประมาณใหม่ (บาท)' : 'New Budget (THB)',
                  prefixText: '฿ ',
                ),
              ),
            ],
          ),
          footer: AdaptiveFormFooter(
            cancelLabel: isThai ? 'ยกเลิก' : 'Cancel',
            submitLabel: isThai ? 'บันทึก' : 'Save',
            leadingAction: TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: VaultTheme.negative(ctx),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 44),
              ),
              icon: const Icon(Icons.delete_outline_rounded, size: 18),
              label: Text(
                isThai ? 'ลบงบ' : 'Delete',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              onPressed: () async {
                final confirm = await showDialog<bool>(
                  context: ctx,
                  builder: (confirmCtx) => AlertDialog(
                    title: Text(isThai ? 'ยืนยันลบงบประมาณ' : 'Delete Budget'),
                    content: Text(
                      isThai
                          ? 'คุณต้องการลบงบประมาณของหมวดหมู่ "$catName" ใช่หรือไม่? (ไม่กระทบกับบันทึกค่าใช้จ่ายที่มีอยู่)'
                          : 'Do you want to delete budget for "$catName"? (Does not affect existing transactions)',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(confirmCtx).pop(false),
                        child: Text(isThai ? 'ยกเลิก' : 'Cancel'),
                      ),
                      FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: VaultTheme.negative(confirmCtx)),
                        onPressed: () => Navigator.of(confirmCtx).pop(true),
                        child: Text(isThai ? 'ลบงบประมาณ' : 'Delete Budget'),
                      ),
                    ],
                  ),
                );
                if (confirm == true) {
                  await ref.read(budgetsDaoProvider).deleteBudget(b.budgetId);
                  ref.read(transactionsVersionProvider.notifier).state++;
                  if (ctx.mounted) Navigator.of(ctx).pop();
                  if (mounted) setState(() {});
                }
              },
            ),
            onCancel: () => Navigator.of(ctx).pop(),
            onSubmit: () async {
              final money = Money.tryParse(amountController.text.trim().replaceAll(',', ''));
              if (money != null && money.satang > 0) {
                await ref.read(budgetsDaoProvider).setBudget(
                      categoryId: b.categoryId,
                      limitSatang: money.satang,
                    );
                ref.read(transactionsVersionProvider.notifier).state++;
                if (ctx.mounted) Navigator.of(ctx).pop();
                if (mounted) setState(() {});
              }
            },
          ),
        );
      },
    );
  }

  Future<void> _showProjectFormDialog(BuildContext context, [Project? existing]) async {
    final nameController = TextEditingController(text: existing?.name ?? '');
    final descController = TextEditingController(text: existing?.description ?? '');
    final initialBudgetStr = existing != null
        ? (existing.targetBudgetSatang % 100 == 0
            ? '${existing.targetBudgetSatang ~/ 100}'
            : Money(existing.targetBudgetSatang).toDecimal.toString())
        : '';
    final budgetController = TextEditingController(text: initialBudgetStr);
    DateTime startDate = existing?.startDate ?? DateTime.now();
    DateTime endDate = existing?.endDate ?? DateTime.now().add(const Duration(days: 30));

    await showAdaptiveFormModal<void>(
      context: context,
      builder: (ctx, isBottomSheet) {
        final isThai = Localizations.localeOf(ctx).languageCode == 'th';
        final primaryText = VaultTheme.primaryText(ctx);
        final secondaryText = VaultTheme.secondaryText(ctx);
        final border = VaultTheme.border(ctx);
        final surfaceSubtle = VaultTheme.surfaceSubtle(ctx);
        final accent = VaultTheme.accent(ctx);
        final isDark = VaultTheme.isDark(ctx);

        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            Widget buildDateTile({
              required String label,
              required DateTime date,
              required IconData icon,
              required ValueChanged<DateTime> onPicked,
            }) {
              return Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: dialogCtx,
                      initialDate: date,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2050),
                    );
                    if (picked != null) {
                      onPicked(picked);
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                    decoration: BoxDecoration(
                      color: surfaceSubtle.withValues(alpha: isDark ? 0.50 : 0.60),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: border.withValues(alpha: 0.6), width: 0.7),
                    ),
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
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Icon(icon, size: 15, color: accent),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: VaultTheme.tabular(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: primaryText,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }

            return AdaptiveFormModalShell(
              isBottomSheet: isBottomSheet,
              title: existing == null
                  ? (isThai ? 'สร้างโครงการพิเศษใหม่' : 'New Special Project')
                  : (isThai ? 'แก้ไขโครงการ' : 'Edit Project'),
              leadingIcon: Icons.flag_rounded,
              maxDialogWidth: 500,
              body: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: nameController,
                    style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 14),
                    decoration: AdaptiveFormModalShell.inputDecoration(
                      dialogCtx,
                      labelText: isThai ? 'ชื่อโครงการ *' : 'Project Name *',
                      hintText: isThai ? 'เช่น เที่ยวญี่ปุ่น, รีโนเวทบ้าน' : 'e.g. Japan Trip, Renovation',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: budgetController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
                    ],
                    style: VaultTheme.tabular(fontSize: 15, fontWeight: FontWeight.w700, color: primaryText),
                    decoration: AdaptiveFormModalShell.inputDecoration(
                      dialogCtx,
                      labelText: isThai ? 'งบประมาณเป้าหมาย (บาท) *' : 'Target Budget (THB) *',
                      hintText: '0.00',
                      prefixText: '฿ ',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: descController,
                    maxLines: 2,
                    style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 13.5),
                    decoration: AdaptiveFormModalShell.inputDecoration(
                      dialogCtx,
                      labelText: isThai ? 'คำอธิบาย / รายละเอียด (ไม่บังคับ)' : 'Description (Optional)',
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    isThai ? 'ระยะเวลาโครงการ' : 'Project Period',
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: secondaryText,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      buildDateTile(
                        label: isThai ? 'วันเริ่มต้น' : 'Start Date',
                        date: startDate,
                        icon: Icons.calendar_today_rounded,
                        onPicked: (d) => setDialogState(() => startDate = d),
                      ),
                      const SizedBox(width: 8),
                      buildDateTile(
                        label: isThai ? 'วันสิ้นสุด' : 'End Date',
                        date: endDate,
                        icon: Icons.event_rounded,
                        onPicked: (d) => setDialogState(() => endDate = d),
                      ),
                    ],
                  ),
                ],
              ),
              footer: AdaptiveFormFooter(
                cancelLabel: isThai ? 'ยกเลิก' : 'Cancel',
                submitLabel: isThai ? 'บันทึก' : 'Save',
                onCancel: () => Navigator.of(ctx).pop(),
                onSubmit: () async {
                  final name = nameController.text.trim();
                  final budgetMoney = Money.tryParse(budgetController.text.trim().replaceAll(',', ''));
                  if (name.isEmpty || budgetMoney == null || budgetMoney.satang <= 0) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          isThai
                              ? 'กรุณาระบุชื่อโครงการและงบประมาณให้ถูกต้อง'
                              : 'Please enter a valid project name and budget',
                        ),
                      ),
                    );
                    return;
                  }

                  final projectsDao = ref.read(projectsDaoProvider);
                  final now = DateTime.now();

                  if (existing == null) {
                    await projectsDao.createProject(
                      ProjectsCompanion.insert(
                        id: const Uuid().v4(),
                        name: name,
                        description: Value(descController.text.trim().isEmpty ? null : descController.text.trim()),
                        targetBudgetSatang: budgetMoney.satang,
                        startDate: startDate,
                        endDate: endDate,
                        isActive: const Value(true),
                        createdAt: now,
                        updatedAt: now,
                      ),
                    );
                  } else {
                    await projectsDao.updateProject(
                      ProjectsCompanion(
                        id: Value(existing.id),
                        name: Value(name),
                        description: Value(descController.text.trim().isEmpty ? null : descController.text.trim()),
                        targetBudgetSatang: Value(budgetMoney.satang),
                        startDate: Value(startDate),
                        endDate: Value(endDate),
                        updatedAt: Value(now),
                      ),
                    );
                  }

                  if (ctx.mounted) Navigator.of(ctx).pop();
                  if (mounted) setState(() {});
                },
              ),
            );
          },
        );
      },
    );
  }
}
