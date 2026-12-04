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
import '../../../../core/widgets/budget_progress_bar.dart';
import '../../../../core/widgets/category_color_helper.dart';
import '../../../../core/widgets/category_name_helper.dart';
import '../../../../l10n/app_localizations.dart';
import '../../categories/presentation/categories_screen.dart';
import '../../categories/presentation/category_form_dialog.dart';
import '../../transactions/presentation/transaction_list_screen.dart';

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
                      if (_tabController.index == 0)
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
    final now = DateTime.now();
    final isLumi = VaultTheme.isLumi(context);
    final isDark = VaultTheme.isDark(context);
    final ext = VaultTheme.extension(context);
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final l10n = AppLocalizations.of(context);

    return FutureBuilder<List<CategoryBudgetStatus>>(
      future: bgDao.getBudgetStatusForMonth(now.year, now.month),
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

        final budgets = snapshot.data ?? [];
        if (budgets.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.pie_chart_outline, size: 60, color: VaultTheme.mutedText(context)),
                const SizedBox(height: 14),
                Text(
                  l10n?.budgetEmptyCategories ??
                      (isThai ? 'ยังไม่ได้ตั้งงบประมาณสำหรับหมวดหมู่ใดๆ' : 'No category budgets set yet'),
                  style: TextStyle(color: VaultTheme.secondaryText(context), fontSize: 15),
                ),
                const SizedBox(height: 14),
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
              ],
            ),
          );
        }

        int totalLimit = 0;
        int totalSpent = 0;
        for (final b in budgets) {
          totalLimit += b.limitSatang;
          totalSpent += b.spentSatang;
        }

        final totalRemaining = totalLimit - totalSpent;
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
                ],
              ),
            ),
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
        );
      },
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

        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
          itemCount: projectStatuses.length,
          separatorBuilder: (_, _) => Divider(height: 1, thickness: 0.7, color: hairlineColor),
          itemBuilder: (context, index) {
            final ps = projectStatuses[index];
            final p = ps.project;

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

            return Theme(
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
                    const SizedBox(width: 8),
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
            );
          },
        );
      },
    );
  }

  Future<void> _showAddBudgetDialog(BuildContext context) async {
    var categories = await ref.read(categoriesDaoProvider).getActiveCategories('expense');
    String? selectedCatId = categories.isNotEmpty ? categories.first.id : null;
    final amountController = TextEditingController();

    if (!context.mounted) return;

    await showDialog(
      context: context,
      builder: (ctx) {
        final isThai = Localizations.localeOf(context).languageCode == 'th';
        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            return AlertDialog(
              title: Text(isThai ? 'ตั้งงบประมาณรายเดือน' : 'Set Monthly Budget'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          decoration: InputDecoration(
                            labelText: isThai ? 'เลือกหมวดหมู่' : 'Select Category',
                            border: const OutlineInputBorder(),
                          ),
                          isExpanded: true,
                          initialValue: selectedCatId,
                          items: categories
                              .map((c) => DropdownMenuItem(
                                    value: c.id,
                                    child: Row(
                                      children: [
                                        CategoryColorHelper.buildCategorySquircleBadge(
                                          context,
                                          icon: c.icon,
                                          color: CategoryColorHelper.getColor(c.color, categoryName: c.nameTh, iconName: c.icon),
                                          size: 26,
                                          iconSize: 15,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            c.localizedName(context),
                                            overflow: TextOverflow.ellipsis,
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
                          icon: const Icon(Icons.add, size: 20),
                          onPressed: () async {
                            Navigator.of(ctx).pop('_create_new_category_');
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: amountController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                    ],
                    decoration: InputDecoration(
                      labelText: isThai ? 'จำนวนเงินงบประมาณ (บาท)' : 'Budget Amount (THB)',
                      prefixText: '฿ ',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(isThai ? 'ยกเลิก' : 'Cancel')),
                FilledButton(
                  onPressed: () async {
                    final amount = double.tryParse(amountController.text.trim()) ?? 0.0;
                    if (amount > 0 && selectedCatId != null) {
                      final satang = (amount * 100).round();
                      await ref.read(budgetsDaoProvider).setBudget(categoryId: selectedCatId!, limitSatang: satang);
                      if (ctx.mounted) Navigator.of(ctx).pop();
                      if (mounted) setState(() {});
                    }
                  },
                  child: Text(isThai ? 'บันทึก' : 'Save'),
                ),
              ],
            );
          },
        );
      },
    ).then((result) async {
      if (result == '_create_new_category_' && context.mounted) {
        final newCat = await CategoryFormDialog.show(context, initialType: 'expense');
        if (newCat != null && context.mounted) {
          final updatedCategories = await ref.read(categoriesDaoProvider).getActiveCategories('expense');
          if (context.mounted) {
            String? preselect = newCat.id;
            await _showAddBudgetDialogWithPreselect(context, updatedCategories, preselect);
          }
        }
      }
    });
  }

  Future<void> _showAddBudgetDialogWithPreselect(
    BuildContext context,
    List<Category> categories,
    String? preselectedId,
  ) async {
    String? selectedCatId = preselectedId ?? (categories.isNotEmpty ? categories.first.id : null);
    final amountController = TextEditingController();

    await showDialog(
      context: context,
      builder: (ctx) {
        final isThai = Localizations.localeOf(ctx).languageCode == 'th';
        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            return AlertDialog(
              insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
              title: Text(isThai ? 'ตั้งงบประมาณรายเดือน' : 'Set Monthly Budget'),
              content: SizedBox(
                width: 440,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            decoration: InputDecoration(
                              labelText: isThai ? 'เลือกหมวดหมู่' : 'Select Category',
                              border: const OutlineInputBorder(),
                            ),
                            isExpanded: true,
                            initialValue: selectedCatId,
                            items: categories
                                .map((c) => DropdownMenuItem(
                                      value: c.id,
                                      child: Row(
                                        children: [
                                          CategoryColorHelper.buildCategorySquircleBadge(
                                            context,
                                            icon: c.icon,
                                            color: CategoryColorHelper.getColor(c.color, categoryName: c.nameTh, iconName: c.icon),
                                            size: 26,
                                            iconSize: 15,
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Text(
                                              c.localizedName(context),
                                              overflow: TextOverflow.ellipsis,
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
                          message: isThai ? 'สร้างหมวดหมู่ใหม่' : 'Create New Category',
                          child: IconButton.filled(
                            icon: const Icon(Icons.add, size: 20),
                            onPressed: () async {
                              Navigator.of(ctx).pop('_create_new_category_');
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: amountController,
                      autofocus: true,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                      ],
                      decoration: InputDecoration(
                        labelText: isThai ? 'จำนวนเงินงบประมาณ (บาท)' : 'Budget Amount (THB)',
                        prefixText: '฿ ',
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(isThai ? 'ยกเลิก' : 'Cancel')),
                FilledButton(
                  onPressed: () async {
                    final amount = double.tryParse(amountController.text.trim()) ?? 0.0;
                    if (amount > 0 && selectedCatId != null) {
                      final satang = (amount * 100).round();
                      await ref.read(budgetsDaoProvider).setBudget(categoryId: selectedCatId!, limitSatang: satang);
                      if (ctx.mounted) Navigator.of(ctx).pop();
                      if (mounted) setState(() {});
                    }
                  },
                  child: Text(isThai ? 'บันทึก' : 'Save'),
                ),
              ],
            );
          },
        );
      },
    ).then((result) async {
      if (result == '_create_new_category_' && context.mounted) {
        final newCat = await CategoryFormDialog.show(context, initialType: 'expense');
        if (newCat != null && context.mounted) {
          final updatedCategories = await ref.read(categoriesDaoProvider).getActiveCategories('expense');
          if (context.mounted) {
            String? preselect = newCat.id;
            await _showAddBudgetDialogWithPreselect(context, updatedCategories, preselect);
          }
        }
      }
    });
  }

  Future<void> _showEditBudgetDialog(BuildContext context, CategoryBudgetStatus b) async {
    final amountController = TextEditingController(text: (b.limitSatang / 100).toStringAsFixed(0));
    final catName = b.localizedName(context);

    await showDialog(
      context: context,
      builder: (ctx) {
        final isThai = Localizations.localeOf(ctx).languageCode == 'th';
        return AlertDialog(
          insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
          title: Text(isThai ? 'แก้ไขงบประมาณ: $catName' : 'Edit Budget: $catName'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${isThai ? "ใช้ไปแล้วในเดือนนี้" : "Spent this month"}: ${Money(b.spentSatang).format(symbol: "฿")}',
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: amountController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                  ],
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: isThai ? 'งบประมาณใหม่ (บาท)' : 'New Budget (THB)',
                    prefixText: '฿ ',
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              style: TextButton.styleFrom(foregroundColor: Colors.red),
              onPressed: () async {
                final confirm = await showDialog<bool>(
                  context: ctx,
                  builder: (confirmCtx) => AlertDialog(
                    title: Text(isThai ? 'ยืนยันลบงบประมาณ' : 'Delete Budget'),
                    content: Text(
                        isThai
                            ? 'คุณต้องการลบงบประมาณของหมวดหมู่ "$catName" ใช่หรือไม่? (ไม่กระทบกับบันทึกค่าใช้จ่ายที่มีอยู่)'
                            : 'Do you want to delete budget for "$catName"? (Does not affect existing transactions)'),
                    actions: [
                      TextButton(onPressed: () => Navigator.of(confirmCtx).pop(false), child: Text(isThai ? 'ยกเลิก' : 'Cancel')),
                      FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: Colors.red),
                        onPressed: () => Navigator.of(confirmCtx).pop(true),
                        child: Text(isThai ? 'ลบงบประมาณ' : 'Delete Budget'),
                      ),
                    ],
                  ),
                );
                if (confirm == true) {
                  await ref.read(budgetsDaoProvider).deleteBudget(b.budgetId);
                  if (ctx.mounted) Navigator.of(ctx).pop();
                  if (mounted) setState(() {});
                }
              },
              child: Text(isThai ? 'ลบงบประมาณ' : 'Delete Budget'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(isThai ? 'ยกเลิก' : 'Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final amount = double.tryParse(amountController.text.trim()) ?? 0.0;
                if (amount > 0) {
                  final satang = (amount * 100).round();
                  await ref.read(budgetsDaoProvider).setBudget(categoryId: b.categoryId, limitSatang: satang);
                  if (ctx.mounted) Navigator.of(ctx).pop();
                  if (mounted) setState(() {});
                }
              },
              child: Text(isThai ? 'บันทึก' : 'Save'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showProjectFormDialog(BuildContext context, [Project? existing]) async {
    final nameController = TextEditingController(text: existing?.name ?? '');
    final descController = TextEditingController(text: existing?.description ?? '');
    final budgetController = TextEditingController(
      text: existing != null ? (existing.targetBudgetSatang / 100).toStringAsFixed(0) : '',
    );
    DateTime startDate = existing?.startDate ?? DateTime.now();
    DateTime endDate = existing?.endDate ?? DateTime.now().add(const Duration(days: 30));

    await showDialog(
      context: context,
      builder: (ctx) {
        final isThai = Localizations.localeOf(ctx).languageCode == 'th';
        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            return AlertDialog(
              insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
              title: Text(existing == null
                  ? (isThai ? 'สร้างโครงการพิเศษใหม่' : 'New Special Project')
                  : (isThai ? 'แก้ไขโครงการ' : 'Edit Project')),
              content: SizedBox(
                width: 440,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: nameController,
                        decoration: InputDecoration(
                          labelText: isThai ? 'ชื่อโครงการ *' : 'Project Name *',
                          hintText: isThai ? 'เช่น เที่ยวญี่ปุ่น, รีโนเวทบ้าน, จัดงานแต่ง' : 'e.g. Japan Trip, Home Renovation, Wedding',
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: budgetController,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                        ],
                        decoration: InputDecoration(
                          labelText: isThai ? 'งบประมาณเป้าหมาย (บาท) *' : 'Target Budget (THB) *',
                          prefixText: '฿ ',
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: descController,
                        decoration: InputDecoration(
                          labelText: isThai ? 'คำอธิบาย / รายละเอียด (ไม่บังคับ)' : 'Description (Optional)',
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                        maxLines: 2,
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          border: Border.all(color: Theme.of(dialogCtx).dividerColor),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isThai ? 'ระยะเวลาโครงการ' : 'Project Period',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: Theme.of(dialogCtx).hintColor,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(8),
                                    onTap: () async {
                                      final picked = await showDatePicker(
                                        context: dialogCtx,
                                        initialDate: startDate,
                                        firstDate: DateTime(2020),
                                        lastDate: DateTime(2050),
                                      );
                                      if (picked != null) {
                                        setDialogState(() => startDate = picked);
                                      }
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                      decoration: BoxDecoration(
                                        color: Theme.of(dialogCtx).colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            isThai ? 'วันเริ่มต้น' : 'Start Date',
                                            style: TextStyle(fontSize: 11, color: Theme.of(dialogCtx).hintColor),
                                          ),
                                          const SizedBox(height: 4),
                                          Row(
                                            children: [
                                              Icon(Icons.calendar_today, size: 15, color: VaultTheme.accent(dialogCtx)),
                                              const SizedBox(width: 6),
                                              Text(
                                                '${startDate.day.toString().padLeft(2, '0')}/${startDate.month.toString().padLeft(2, '0')}/${startDate.year}',
                                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(8),
                                    onTap: () async {
                                      final picked = await showDatePicker(
                                        context: dialogCtx,
                                        initialDate: endDate,
                                        firstDate: DateTime(2020),
                                        lastDate: DateTime(2050),
                                      );
                                      if (picked != null) {
                                        setDialogState(() => endDate = picked);
                                      }
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                      decoration: BoxDecoration(
                                        color: Theme.of(dialogCtx).colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            isThai ? 'วันสิ้นสุด' : 'End Date',
                                            style: TextStyle(fontSize: 11, color: Theme.of(dialogCtx).hintColor),
                                          ),
                                          const SizedBox(height: 4),
                                          Row(
                                            children: [
                                              Icon(Icons.event, size: 15, color: VaultTheme.accent(dialogCtx)),
                                              const SizedBox(width: 6),
                                              Text(
                                                '${endDate.day.toString().padLeft(2, '0')}/${endDate.month.toString().padLeft(2, '0')}/${endDate.year}',
                                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(isThai ? 'ยกเลิก' : 'Cancel')),
                FilledButton(
                  onPressed: () async {
                    final name = nameController.text.trim();
                    final budget = double.tryParse(budgetController.text.trim()) ?? 0.0;
                    if (name.isEmpty || budget <= 0) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(isThai
                              ? 'กรุณาระบุชื่อโครงการและงบประมาณให้ถูกต้อง'
                              : 'Please enter a valid project name and budget'),
                        ),
                      );
                      return;
                    }

                    final satang = (budget * 100).round();
                    final projectsDao = ref.read(projectsDaoProvider);
                    final now = DateTime.now();

                    if (existing == null) {
                      await projectsDao.createProject(
                        ProjectsCompanion.insert(
                          id: const Uuid().v4(),
                          name: name,
                          description: Value(descController.text.trim().isEmpty ? null : descController.text.trim()),
                          targetBudgetSatang: satang,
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
                          targetBudgetSatang: Value(satang),
                          startDate: Value(startDate),
                          endDate: Value(endDate),
                          updatedAt: Value(now),
                        ),
                      );
                    }

                    if (ctx.mounted) Navigator.of(ctx).pop();
                    if (mounted) setState(() {});
                  },
                  child: Text(isThai ? 'บันทึก' : 'Save'),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
