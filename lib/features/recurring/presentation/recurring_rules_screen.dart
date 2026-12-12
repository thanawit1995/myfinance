import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/vault_theme.dart';
import '../../../../l10n/app_localizations.dart';
import 'recurring_rule_dialog.dart';

class RecurringRulesScreen extends ConsumerStatefulWidget {
  const RecurringRulesScreen({super.key});

  @override
  ConsumerState<RecurringRulesScreen> createState() => _RecurringRulesScreenState();
}

class _RecurringRulesScreenState extends ConsumerState<RecurringRulesScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  int _tabIndex = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(_onTabChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        final repaired = await ref
            .read(recurringTransactionsDaoProvider)
            .repairErroneousAutoPostsAndAlignDates();
        if (repaired.isNotEmpty && mounted) {
          _refresh();
        }
      } catch (_) {}
    });
  }

  void _onTabChanged() {
    if (_tabController.index != _tabIndex && mounted) {
      setState(() => _tabIndex = _tabController.index);
    }
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _processDueRules(AppLocalizations l10n) async {
    final dao = ref.read(recurringTransactionsDaoProvider);
    final count = await dao.processDueRules();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            count > 0 ? l10n.recurringProcessedCount(count) : l10n.recurringNoneDue,
          ),
          backgroundColor:
              count > 0 ? VaultTheme.positive(context) : VaultTheme.secondaryText(context),
        ),
      );
      _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final accent = VaultTheme.accent(context);
    final border = VaultTheme.border(context);

    return Scaffold(
      backgroundColor: VaultTheme.background(context),
      appBar: AppBar(
        backgroundColor: VaultTheme.background(context),
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          l10n.recurringTitle,
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: primaryText,
            height: 1.3,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.sync_rounded, size: 21),
            tooltip: l10n.recurringProcessTooltip,
            onPressed: () => _processDueRules(l10n),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(44),
          child: Column(
            children: [
              TabBar(
                controller: _tabController,
                labelColor: accent,
                unselectedLabelColor: secondaryText,
                indicatorColor: accent,
                indicatorWeight: 2.2,
                labelStyle: const TextStyle(
                  fontFamily: VaultTheme.fontFamily,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  height: 1.3,
                ),
                unselectedLabelStyle: const TextStyle(
                  fontFamily: VaultTheme.fontFamily,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  height: 1.3,
                ),
                tabs: [
                  Tab(
                    height: 42,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.repeat_rounded, size: 17),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(l10n.recurringTabSaved, overflow: TextOverflow.ellipsis),
                        ),
                      ],
                    ),
                  ),
                  Tab(
                    height: 42,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.calendar_month_outlined, size: 17),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(l10n.recurringTabForecast, overflow: TextOverflow.ellipsis),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Divider(height: 1, thickness: 0.6, color: border.withValues(alpha: 0.7)),
            ],
          ),
        ),
      ),
      floatingActionButton: _tabIndex == 0
          ? FloatingActionButton.extended(
              key: const Key('recurring_fab_create'),
              onPressed: () async {
                final created = await RecurringRuleDialog.show(context);
                if (created == true) _refresh();
              },
              icon: const Icon(Icons.add_rounded),
              label: Text(
                l10n.recurringNewRule,
                style: const TextStyle(fontFamily: VaultTheme.fontFamily, fontWeight: FontWeight.w700),
              ),
            )
          : null,
      body: SafeArea(
        top: false,
        child: TabBarView(
          controller: _tabController,
          children: [
            _RulesListTab(onChanged: _refresh),
            _ProjectionTab(onChanged: _refresh),
          ],
        ),
      ),
    );
  }
}

class _RulesListTab extends ConsumerStatefulWidget {
  final VoidCallback onChanged;

  const _RulesListTab({required this.onChanged});

  @override
  ConsumerState<_RulesListTab> createState() => _RulesListTabState();
}

class _RulesListTabState extends ConsumerState<_RulesListTab> {
  String _selectedType = 'all'; // 'all', 'expense', 'income', 'transfer'

  Color _getTypeColor(String type, BuildContext context) {
    final isDark = VaultTheme.isDark(context);
    switch (type) {
      case 'income':
        return VaultTheme.positive(context);
      case 'expense':
        return VaultTheme.negative(context);
      case 'transfer':
        return isDark ? const Color(0xFF60A5FA) : const Color(0xFF1D4ED8);
      default:
        return VaultTheme.secondaryText(context);
    }
  }

  IconData _getTypeIcon(String type) {
    switch (type) {
      case 'income':
        return Icons.arrow_downward_rounded;
      case 'expense':
        return Icons.arrow_upward_rounded;
      default:
        return Icons.swap_horiz_rounded;
    }
  }

  String _formatAmountPrefix(String type) {
    switch (type) {
      case 'income':
        return '+';
      case 'expense':
        return '-';
      default:
        return '';
    }
  }

  String _formatFrequency(RecurringRule rule, AppLocalizations l10n) {
    final n = rule.intervalUnits;
    switch (rule.frequency) {
      case 'daily':
        return n > 1 ? l10n.recurringEveryNDays(n) : l10n.recurringFreqDaily;
      case 'weekly':
        return n > 1 ? l10n.recurringEveryNWeeks(n) : l10n.recurringFreqWeekly;
      case 'monthly':
        if (n == 1 && rule.dayOfMonth != null) {
          return l10n.recurringEveryDayOfMonth(rule.dayOfMonth!);
        }
        final base = l10n.recurringEveryNMonths(n);
        return rule.dayOfMonth != null
            ? '$base (${l10n.recurringDayOfMonthShort(rule.dayOfMonth!)})'
            : base;
      case 'yearly':
        return n > 1 ? l10n.recurringEveryNYears(n) : l10n.recurringFreqYearly;
      default:
        return rule.frequency;
    }
  }

  Widget _buildFilterPill(
    BuildContext context, {
    required String type,
    required String label,
    required int count,
  }) {
    final isSelected = _selectedType == type;
    final accent = VaultTheme.accent(context);
    final border = VaultTheme.border(context);
    final primaryText = VaultTheme.primaryText(context);
    final isDark = VaultTheme.isDark(context);

    return Material(
      color: isSelected
          ? accent
          : VaultTheme.surfaceSubtle(context).withValues(alpha: isDark ? 0.65 : 0.8),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        key: Key('recurring_filter_$type'),
        onTap: () => setState(() => _selectedType = type),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          height: 29,
          padding: const EdgeInsets.symmetric(horizontal: 9.5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isSelected ? accent : border.withValues(alpha: 0.65),
              width: 0.65,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            '$label ($count)',
            style: TextStyle(
              fontFamily: VaultTheme.fontFamily,
              fontSize: 11.5,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              color: isSelected
                  ? (isDark ? const Color(0xFF111315) : Colors.white)
                  : primaryText,
              height: 1.25,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMonthlySummaryStrip(
    BuildContext context,
    AppLocalizations l10n,
    List<RecurringRule> rules,
  ) {
    int monthlyIncomeSatang = 0;
    int monthlyExpenseSatang = 0;

    for (final r in rules) {
      if (!r.isActive || r.frequency != 'monthly' || r.intervalUnits != 1) continue;
      if (r.transactionType == 'income') {
        monthlyIncomeSatang += r.amountSatang;
      } else if (r.transactionType == 'expense') {
        monthlyExpenseSatang += r.amountSatang;
      }
    }

    final border = VaultTheme.border(context);
    final surfaceSubtle = VaultTheme.surfaceSubtle(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final positive = VaultTheme.positive(context);
    final negative = VaultTheme.negative(context);
    final isDark = VaultTheme.isDark(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: surfaceSubtle.withValues(alpha: isDark ? 0.55 : 0.7),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border.withValues(alpha: 0.55), width: 0.65),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(Icons.arrow_downward_rounded, size: 13, color: positive),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        l10n.recurringMonthlyIn,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: VaultTheme.fontFamily,
                          fontSize: 11,
                          color: secondaryText,
                          height: 1.25,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '+${Money(monthlyIncomeSatang).format(symbol: '฿')}',
                    style: VaultTheme.tabular(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: positive,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: 0.75,
            height: 28,
            margin: const EdgeInsets.symmetric(horizontal: 10),
            color: border.withValues(alpha: 0.7),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(Icons.arrow_upward_rounded, size: 13, color: negative),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        l10n.recurringMonthlyOut,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: VaultTheme.fontFamily,
                          fontSize: 11,
                          color: secondaryText,
                          height: 1.25,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '-${Money(monthlyExpenseSatang).format(symbol: '฿')}',
                    style: VaultTheme.tabular(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: negative,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(transactionsVersionProvider);
    final dao = ref.watch(recurringTransactionsDaoProvider);
    final l10n = AppLocalizations.of(context)!;
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final border = VaultTheme.border(context);
    final secondaryText = VaultTheme.secondaryText(context);

    return FutureBuilder(
      future: Future.wait([
        dao.getAllRules(),
        ref.read(accountsDaoProvider).getActiveAccounts(),
      ]),
      builder: (context, AsyncSnapshot<List<dynamic>> snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          return Center(child: Text('${snapshot.error}'));
        }

        final rules = (snapshot.data?[0] as List<RecurringRule>?) ?? [];
        final accounts = (snapshot.data?[1] as List<Account>?) ?? [];
        final accountsMap = {for (final a in accounts) a.id: a};

        final filteredRules = rules.where((r) {
          if (_selectedType == 'all') return true;
          return r.transactionType == _selectedType;
        }).toList();

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: Column(
              children: [
                if (rules.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildMonthlySummaryStrip(context, l10n, rules),
                        const SizedBox(height: 8),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              _buildFilterPill(
                                context,
                                type: 'all',
                                label: l10n.recurringFilterAll,
                                count: rules.length,
                              ),
                              const SizedBox(width: 5),
                              _buildFilterPill(
                                context,
                                type: 'expense',
                                label: l10n.recurringFilterExpense,
                                count: rules.where((r) => r.transactionType == 'expense').length,
                              ),
                              const SizedBox(width: 5),
                              _buildFilterPill(
                                context,
                                type: 'income',
                                label: l10n.recurringFilterIncome,
                                count: rules.where((r) => r.transactionType == 'income').length,
                              ),
                              const SizedBox(width: 5),
                              _buildFilterPill(
                                context,
                                type: 'transfer',
                                label: l10n.recurringFilterTransfer,
                                count: rules.where((r) => r.transactionType == 'transfer').length,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, thickness: 0.6, color: border.withValues(alpha: 0.65)),
                ],

                Expanded(
                  child: rules.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(32),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.repeat_on_outlined,
                                size: 56,
                                color: VaultTheme.accent(context).withValues(alpha: 0.7),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                l10n.recurringEmptyTitle,
                                style: TextStyle(
                                  fontFamily: VaultTheme.fontFamily,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: VaultTheme.primaryText(context),
                                  height: 1.3,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                l10n.recurringEmptyDesc,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontFamily: VaultTheme.fontFamily,
                                  fontSize: 13,
                                  color: secondaryText,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                        )
                      : filteredRules.isEmpty
                          ? Center(
                              child: Text(
                                l10n.recurringEmptyCategory,
                                style: TextStyle(color: secondaryText, height: 1.3),
                              ),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.only(top: 4, bottom: 104),
                              itemCount: filteredRules.length,
                              separatorBuilder: (context, index) => Divider(
                                height: 1,
                                thickness: 0.5,
                                indent: 60,
                                endIndent: 16,
                                color: border.withValues(alpha: 0.5),
                              ),
                              itemBuilder: (context, index) {
                                final rule = filteredRules[index];
                                final isDue = !rule.nextRunDate.isAfter(today);
                                final sourceAcc = accountsMap[rule.sourceAccountId];
                                final destAcc = rule.destinationAccountId != null
                                    ? accountsMap[rule.destinationAccountId]
                                    : null;

                                return _buildCompactRuleRow(
                                  context: context,
                                  l10n: l10n,
                                  dao: dao,
                                  rule: rule,
                                  isDue: isDue,
                                  isThai: isThai,
                                  sourceAcc: sourceAcc,
                                  destAcc: destAcc,
                                );
                              },
                            ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildCompactRuleRow({
    required BuildContext context,
    required AppLocalizations l10n,
    required dynamic dao,
    required RecurringRule rule,
    required bool isDue,
    required bool isThai,
    required Account? sourceAcc,
    required Account? destAcc,
  }) {
    final isDark = VaultTheme.isDark(context);
    final typeColor = _getTypeColor(rule.transactionType, context);
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final positive = VaultTheme.positive(context);
    final negative = VaultTheme.negative(context);
    final mutedText = VaultTheme.mutedText(context);

    final Color badgeBg;
    final Color badgeFg;
    final String badgeText;

    if (!rule.isActive) {
      badgeBg = VaultTheme.surfaceSubtle(context);
      badgeFg = mutedText;
      badgeText = l10n.recurringBadgePaused;
    } else if (rule.autoPost) {
      badgeBg = positive.withValues(alpha: isDark ? 0.2 : 0.12);
      badgeFg = positive;
      badgeText = l10n.recurringBadgeAuto;
    } else {
      badgeBg = isDark
          ? const Color(0xFFF59E0B).withValues(alpha: 0.22)
          : const Color(0xFFFEF3C7);
      badgeFg = isDark ? const Color(0xFFFCD34D) : const Color(0xFF92400E);
      badgeText = l10n.recurringBadgeManual;
    }

    final accText = sourceAcc != null
        ? (rule.transactionType == 'transfer' && destAcc != null
            ? '${sourceAcc.name} → ${destAcc.name}'
            : sourceAcc.name)
        : '';
    final dateText = DateFormat('d MMM', isThai ? 'th' : 'en_US').format(rule.nextRunDate);
    final freqText = _formatFrequency(rule, l10n);
    final metaLine = accText.isNotEmpty
        ? '$freqText • $dateText • $accText'
        : '$freqText • $dateText';

    return Opacity(
      opacity: rule.isActive ? 1.0 : 0.55,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () async {
            final edited = await RecurringRuleDialog.show(context, rule: rule);
            if (edited == true) widget.onChanged();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Leading squircle icon
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: typeColor.withValues(alpha: isDark ? 0.18 : 0.11),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    _getTypeIcon(rule.transactionType),
                    size: 17,
                    color: typeColor,
                  ),
                ),
                const SizedBox(width: 12),

                // Compact 2-line content
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Line 1: Full-width Title + Amount
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              rule.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: primaryText,
                                height: 1.25,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${_formatAmountPrefix(rule.transactionType)}${Money(rule.amountSatang).format(symbol: '฿')}',
                            style: VaultTheme.tabular(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: typeColor,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),

                      // Line 2: Badge + Schedule/Date/Account (+ Post Now + Compact Switch + Menu)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: badgeBg,
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              badgeText,
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: badgeFg,
                                height: 1.25,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              metaLine,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontSize: 11.5,
                                fontWeight: (isDue && rule.isActive)
                                    ? FontWeight.w600
                                    : FontWeight.normal,
                                color: (isDue && rule.isActive) ? negative : secondaryText,
                                height: 1.25,
                              ),
                            ),
                          ),
                          if (isDue && !rule.autoPost && rule.isActive) ...[
                            const SizedBox(width: 6),
                            Material(
                              color: VaultTheme.accent(context).withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(12),
                              child: InkWell(
                                onTap: () async {
                                  await dao.postSingleOccurrence(rule.id, rule.nextRunDate);
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(l10n.recurringPostedSingle(rule.title)),
                                      ),
                                    );
                                  }
                                  widget.onChanged();
                                },
                                borderRadius: BorderRadius.circular(12),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  child: Text(
                                    l10n.recurringPostNow,
                                    style: TextStyle(
                                      fontFamily: VaultTheme.fontFamily,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: VaultTheme.accent(context),
                                      height: 1.25,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(width: 6),
                          SizedBox(
                            width: 34,
                            height: 20,
                            child: FittedBox(
                              fit: BoxFit.contain,
                              child: Switch(
                                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                value: rule.isActive,
                                onChanged: (val) async {
                                  await dao.toggleActive(rule.id, val);
                                  widget.onChanged();
                                },
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          PopupMenuButton<String>(
                            padding: EdgeInsets.zero,
                            tooltip: l10n.recurringOptions,
                            popUpAnimationStyle: const AnimationStyle(
                              curve: Curves.easeOutCubic,
                              reverseCurve: Curves.easeInCubic,
                              duration: Duration(milliseconds: 200),
                              reverseDuration: Duration(milliseconds: 150),
                            ),
                            child: SizedBox(
                              width: 22,
                              height: 20,
                              child: Center(
                                child: Icon(
                                  Icons.more_vert_rounded,
                                  size: 18,
                                  color: secondaryText,
                                ),
                              ),
                            ),
                            onSelected: (action) async {
                              if (action == 'edit') {
                                final edited = await RecurringRuleDialog.show(context, rule: rule);
                                if (edited == true) widget.onChanged();
                              } else if (action == 'delete') {
                                final confirm = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    backgroundColor: VaultTheme.surface(ctx),
                                    title: Text(
                                      l10n.recurringDeleteTitle,
                                      style: TextStyle(color: VaultTheme.primaryText(ctx)),
                                    ),
                                    content: Text(
                                      l10n.recurringDeleteConfirm(rule.title),
                                      style: TextStyle(color: VaultTheme.secondaryText(ctx)),
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.of(ctx).pop(false),
                                        child: Text(l10n.priceSyncCancel),
                                      ),
                                      FilledButton(
                                        style: FilledButton.styleFrom(
                                          backgroundColor: VaultTheme.negative(ctx),
                                        ),
                                        onPressed: () => Navigator.of(ctx).pop(true),
                                        child: Text(l10n.recurringDelete),
                                      ),
                                    ],
                                  ),
                                );
                                if (confirm == true) {
                                  await dao.deleteRule(rule.id);
                                  widget.onChanged();
                                }
                              }
                            },
                            itemBuilder: (ctx) => [
                              PopupMenuItem(
                                value: 'edit',
                                child: Row(
                                  children: [
                                    const Icon(Icons.edit_outlined, size: 16),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        l10n.recurringEdit,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              PopupMenuItem(
                                value: 'delete',
                                child: Row(
                                  children: [
                                    Icon(Icons.delete_outline, size: 16, color: negative),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        l10n.recurringDelete,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(color: negative),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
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
      ),
    );
  }
}

class _ProjectionTab extends ConsumerWidget {
  final VoidCallback onChanged;

  const _ProjectionTab({required this.onChanged});

  String _relativeDueLabel(DateTime projectedDate, DateTime today, AppLocalizations l10n, bool isThai) {
    final target = DateTime(projectedDate.year, projectedDate.month, projectedDate.day);
    final diff = target.difference(today).inDays;
    final dateStr = DateFormat('d MMM', isThai ? 'th' : 'en_US').format(target);
    if (diff <= 0) {
      return '${l10n.recurringDueToday} ($dateStr)';
    }
    if (diff == 1) {
      return '${l10n.recurringDueTomorrow} ($dateStr)';
    }
    return '${l10n.recurringDueInDays(diff)} ($dateStr)';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(transactionsVersionProvider);
    final dao = ref.watch(recurringTransactionsDaoProvider);
    final l10n = AppLocalizations.of(context)!;
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final border = VaultTheme.border(context);
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final positive = VaultTheme.positive(context);
    final negative = VaultTheme.negative(context);
    final isDark = VaultTheme.isDark(context);

    return FutureBuilder(
      future: dao.getUpcoming30Days(windowDays: 30),
      builder: (context, AsyncSnapshot<List<({RecurringRule rule, DateTime projectedDate})>> snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          return Center(child: Text('${snapshot.error}'));
        }

        final items = snapshot.data ?? [];

        int projectedIncomeSatang = 0;
        int projectedExpenseSatang = 0;

        for (final item in items) {
          if (item.rule.transactionType == 'income') {
            projectedIncomeSatang += item.rule.amountSatang;
          } else if (item.rule.transactionType == 'expense') {
            projectedExpenseSatang += item.rule.amountSatang;
          }
        }

        final netSatang = projectedIncomeSatang - projectedExpenseSatang;

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              children: [
                // Compact 30-Day Summary Surface (single subtle container, zero shadow)
                Container(
                  decoration: BoxDecoration(
                    color: VaultTheme.surface(context),
                    borderRadius: BorderRadius.circular(VaultTheme.cardRadius(context)),
                    border: Border.all(color: border.withValues(alpha: 0.75), width: 0.75),
                  ),
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                Icon(Icons.insights_rounded, size: 18, color: VaultTheme.accent(context)),
                                const SizedBox(width: 7),
                                Flexible(
                                  child: Text(
                                    l10n.recurringForecastCashFlow,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: VaultTheme.fontFamily,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14,
                                      color: primaryText,
                                      height: 1.3,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                            decoration: BoxDecoration(
                              color: VaultTheme.accent(context).withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              l10n.recurringForecastItemsCount(items.length),
                              style: VaultTheme.tabular(
                                fontSize: 11.5,
                                color: VaultTheme.accent(context),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Divider(height: 18, thickness: 0.55, color: border.withValues(alpha: 0.65)),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              children: [
                                Text(
                                  l10n.recurringExpectedIn,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 11, color: secondaryText, height: 1.3),
                                ),
                                const SizedBox(height: 3),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    Money(projectedIncomeSatang).format(symbol: '฿'),
                                    style: VaultTheme.tabular(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: positive,
                                    ),
                                    maxLines: 1,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(height: 28, width: 0.75, color: border.withValues(alpha: 0.65)),
                          Expanded(
                            child: Column(
                              children: [
                                Text(
                                  l10n.recurringExpectedOut,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 11, color: secondaryText, height: 1.3),
                                ),
                                const SizedBox(height: 3),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    Money(projectedExpenseSatang).format(symbol: '฿'),
                                    style: VaultTheme.tabular(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: negative,
                                    ),
                                    maxLines: 1,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(height: 28, width: 0.75, color: border.withValues(alpha: 0.65)),
                          Expanded(
                            child: Column(
                              children: [
                                Text(
                                  l10n.recurringExpectedNet,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 11, color: secondaryText, height: 1.3),
                                ),
                                const SizedBox(height: 3),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    Money(netSatang).format(symbol: '฿', showSign: true),
                                    style: VaultTheme.tabular(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: netSatang >= 0 ? positive : negative,
                                    ),
                                    maxLines: 1,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                if (items.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(32),
                    child: Center(
                      child: Text(
                        l10n.recurringForecastEmpty,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: secondaryText, height: 1.35),
                      ),
                    ),
                  )
                else
                  for (int i = 0; i < items.length; i++) ...[
                    Builder(
                      builder: (context) {
                        final item = items[i];
                        final isIncome = item.rule.transactionType == 'income';
                        final isExpense = item.rule.transactionType == 'expense';
                        final itemColor = isIncome
                            ? positive
                            : (isExpense
                                ? negative
                                : (isDark ? const Color(0xFF60A5FA) : const Color(0xFF1D4ED8)));
                        final sign = isIncome ? '+' : (isExpense ? '-' : '');

                        return Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () async {
                              final edited = await RecurringRuleDialog.show(context, rule: item.rule);
                              if (edited == true) onChanged();
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
                              child: Row(
                                children: [
                                  Container(
                                    width: 32,
                                    height: 32,
                                    decoration: BoxDecoration(
                                      color: itemColor.withValues(alpha: isDark ? 0.18 : 0.11),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Icon(
                                      isIncome
                                          ? Icons.arrow_downward_rounded
                                          : (isExpense
                                              ? Icons.arrow_upward_rounded
                                              : Icons.swap_horiz_rounded),
                                      color: itemColor,
                                      size: 16,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item.rule.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: VaultTheme.fontFamily,
                                            fontWeight: FontWeight.w600,
                                            fontSize: 13.5,
                                            color: primaryText,
                                            height: 1.3,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${_relativeDueLabel(item.projectedDate, today, l10n, isThai)} • ${item.rule.autoPost ? l10n.recurringBadgeAuto : l10n.recurringBadgeManual}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: VaultTheme.fontFamily,
                                            fontSize: 11.5,
                                            color: secondaryText,
                                            height: 1.3,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '$sign${Money(item.rule.amountSatang).format(symbol: '฿')}',
                                    style: VaultTheme.tabular(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14,
                                      color: itemColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                    if (i < items.length - 1)
                      Divider(
                        height: 1,
                        thickness: 0.5,
                        indent: 46,
                        color: border.withValues(alpha: 0.5),
                      ),
                  ],
                const SizedBox(height: 36),
              ],
            ),
          ),
        );
      },
    );
  }
}
