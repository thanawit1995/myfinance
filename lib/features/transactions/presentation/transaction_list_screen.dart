import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/database/daos/transactions_dao.dart';
import '../../../../core/money/money.dart';
import '../../../../core/money/wht_calculator.dart';
import '../../../../core/theme/vault_theme.dart';
import '../../../../core/widgets/adaptive_form_modal.dart';
import '../../../../core/widgets/category_color_helper.dart';
import '../../../../core/widgets/category_name_helper.dart';
import '../../../../core/widgets/wht_quick_rate_chips.dart';
import '../../../../l10n/app_localizations.dart';
import '../../investments/domain/investment_tx_helper.dart';
import '../../investments/presentation/investment_linked_tx_dialog.dart';
import '../../investments/presentation/portfolio_screen.dart';
import '../../summary/presentation/spending_calendar_screen.dart';
import 'edit_transaction_dialog.dart';
import '../../../core/widgets/app_dropdown.dart';

class TransactionListScreen extends ConsumerStatefulWidget {
  final String? initialTransactionType; // 'income', 'expense', 'transfer'
  final DateTimeRange? initialDateRange;
  final String? initialCategoryId;
  final String? initialWorkPeriod;
  final String? title;

  const TransactionListScreen({
    super.key,
    this.initialTransactionType,
    this.initialDateRange,
    this.initialCategoryId,
    this.initialWorkPeriod,
    this.title,
  });

  @override
  ConsumerState<TransactionListScreen> createState() => _TransactionListScreenState();
}

class _TransactionListScreenState extends ConsumerState<TransactionListScreen>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  final _searchController = TextEditingController();
  String? _selectedAccountId;
  String? _selectedCategoryId;
  DateTimeRange? _selectedDateRange;
  String? _selectedWorkPeriod;
  String? _selectedType; // null = ทั้งหมด, 'income', 'expense', 'transfer'
  bool _isSearchExpanded = false;

  List<Transaction>? _transactions;
  List<({DateTime date, List<Transaction> txs, int dailyNetSatang})> _groupedSections = const [];
  Map<String, Account> _accountsMap = {};
  Map<String, Category> _categoriesMap = {};
  bool _isLoading = false;
  int _loadGeneration = 0;
  Timer? _searchDebounce;
  StreamSubscription? _dbSubscription;

  List<({DateTime date, List<Transaction> txs, int dailyNetSatang})> _buildGroupedSections(
    List<Transaction> transactions,
  ) {
    if (transactions.isEmpty) return const [];
    final grouped = <DateTime, List<Transaction>>{};
    for (final tx in transactions) {
      final localDate = tx.transactionDate.toLocal();
      final d = DateTime(localDate.year, localDate.month, localDate.day);
      grouped.putIfAbsent(d, () => []).add(tx);
    }
    final sortedDates = grouped.keys.toList()..sort((a, b) => b.compareTo(a));
    return sortedDates.map((date) {
      final dayTxs = grouped[date]!;
      final dailyNetSatang = dayTxs.fold<int>(0, (sum, tx) {
        if (tx.transactionType == 'income') {
          if (!tx.isCleared) return sum;
          return sum + tx.amountThbSatang;
        }
        if (tx.transactionType == 'expense') return sum - tx.amountThbSatang;
        return sum;
      });
      return (date: date, txs: dayTxs, dailyNetSatang: dailyNetSatang);
    }).toList();
  }

  @override
  void initState() {
    super.initState();
    _selectedType = widget.initialTransactionType;
    _selectedDateRange = widget.initialDateRange;
    _selectedCategoryId = widget.initialCategoryId;
    _selectedWorkPeriod = widget.initialWorkPeriod;
    _loadTransactions();
    // Skip initial emission to avoid double-fetching right after initState._loadTransactions()
    _dbSubscription = ref
        .read(transactionsDaoProvider)
        .watchRecentTransactions(limit: 1)
        .skip(1)
        .listen((_) {
      _silentReloadTransactions();
    });
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _dbSubscription?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String _) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) {
        _loadTransactions();
      }
    });
  }

  Future<void> _loadTransactions() async {
    final gen = ++_loadGeneration;
    if (_transactions == null) {
      setState(() => _isLoading = true);
    }
    try {
      final accounts = await ref.read(accountsDaoProvider).getAllAccounts();
      final accountsMap = {for (final a in accounts) a.id: a};
      final categories = await ref.read(categoriesDaoProvider).getAllCategories();
      final categoriesMap = {for (final c in categories) c.id: c};
      final list = await ref.read(transactionsDaoProvider).searchTransactions(
        query: _searchController.text.trim().isEmpty ? null : _searchController.text.trim(),
        startDate: _selectedDateRange?.start,
        endDate: _selectedDateRange?.end.add(const Duration(days: 1)),
        accountId: _selectedAccountId,
        categoryId: _selectedCategoryId,
        transactionType: _selectedType,
        workPeriod: _selectedWorkPeriod,
        excludeInvestments: false,
      );
      if (mounted && gen == _loadGeneration) {
        final sections = _buildGroupedSections(list);
        setState(() {
          _accountsMap = accountsMap;
          _categoriesMap = categoriesMap;
          _transactions = list;
          _groupedSections = sections;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted && gen == _loadGeneration) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _silentReloadTransactions() async {
    final gen = ++_loadGeneration;
    try {
      final accounts = await ref.read(accountsDaoProvider).getAllAccounts();
      final accountsMap = {for (final a in accounts) a.id: a};
      final categories = await ref.read(categoriesDaoProvider).getAllCategories();
      final categoriesMap = {for (final c in categories) c.id: c};
      final list = await ref.read(transactionsDaoProvider).searchTransactions(
        query: _searchController.text.trim().isEmpty ? null : _searchController.text.trim(),
        startDate: _selectedDateRange?.start,
        endDate: _selectedDateRange?.end.add(const Duration(days: 1)),
        accountId: _selectedAccountId,
        categoryId: _selectedCategoryId,
        transactionType: _selectedType,
        workPeriod: _selectedWorkPeriod,
        excludeInvestments: false,
      );
      if (mounted && gen == _loadGeneration) {
        final sections = _buildGroupedSections(list);
        setState(() {
          _accountsMap = accountsMap;
          _categoriesMap = categoriesMap;
          _transactions = list;
          _groupedSections = sections;
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final isDark = VaultTheme.isDark(context);
    final canPop = ModalRoute.of(context)?.canPop ?? false;
    final hasExtraFilters = _selectedAccountId != null ||
        _selectedCategoryId != null ||
        _selectedDateRange != null ||
        _selectedWorkPeriod != null;

    return Scaffold(
      backgroundColor: VaultTheme.background(context),
      appBar: (widget.title != null || canPop)
          ? AppBar(
              backgroundColor: VaultTheme.background(context),
              elevation: 0,
              scrolledUnderElevation: 0,
              title: Text(
                widget.title ?? (l10n?.transactions ?? (isThai ? 'รายการธุรกรรม' : 'Transactions')),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            )
          : null,
      body: SafeArea(
        top: widget.title != null || canPop,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: Column(
              children: [
                // Pill Type Filter + Search & Filter Action Buttons
                Padding(
                  padding: const EdgeInsets.only(left: 16, right: 8, top: 8, bottom: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              _typeChip(
                                label: l10n?.txFilterAll ?? (isThai ? 'ทั้งหมด' : 'All'),
                                value: null,
                                color: VaultTheme.accent(context),
                              ),
                              const SizedBox(width: 6),
                              _typeChip(
                                label: l10n?.txFilterIncome ?? (isThai ? 'รายรับ' : 'Income'),
                                value: 'income',
                                color: VaultTheme.positive(context),
                              ),
                              const SizedBox(width: 6),
                              _typeChip(
                                label: l10n?.txFilterExpense ?? (isThai ? 'รายจ่าย' : 'Expense'),
                                value: 'expense',
                                color: VaultTheme.negative(context),
                              ),
                              const SizedBox(width: 6),
                              _typeChip(
                                label: l10n?.txFilterTransfer ?? (isThai ? 'โอนเงิน' : 'Transfer'),
                                value: 'transfer',
                                color: isDark ? const Color(0xFF93C5FD) : const Color(0xFF1D4ED8),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      // Spending Calendar shortcut
                      IconButton(
                        key: const Key('tx_list_calendar_btn'),
                        icon: Icon(
                          Icons.calendar_month_rounded,
                          color: VaultTheme.secondaryText(context),
                          size: 21,
                        ),
                        tooltip: l10n?.spendingCalendarTooltip ??
                            (isThai ? 'ปฏิทินรายจ่ายรายวัน' : 'Daily Spending Calendar'),
                        visualDensity: VisualDensity.compact,
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const SpendingCalendarScreen(),
                            ),
                          );
                        },
                      ),
                      // Search toggle
                      IconButton(
                        icon: Icon(
                          _isSearchExpanded ? Icons.close : Icons.search_rounded,
                          color: (_isSearchExpanded || _searchController.text.isNotEmpty)
                              ? theme.colorScheme.primary
                              : VaultTheme.secondaryText(context),
                          size: 21,
                        ),
                        tooltip: isThai ? 'ค้นหา' : 'Search',
                        visualDensity: VisualDensity.compact,
                        onPressed: () {
                          setState(() {
                            _isSearchExpanded = !_isSearchExpanded;
                            if (!_isSearchExpanded && _searchController.text.isNotEmpty) {
                              _searchController.clear();
                              _loadTransactions();
                            }
                          });
                        },
                      ),
                      // Advanced filter button with active dot
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          IconButton(
                            icon: Icon(
                              Icons.tune_rounded,
                              color: hasExtraFilters
                                  ? theme.colorScheme.primary
                                  : VaultTheme.secondaryText(context),
                              size: 21,
                            ),
                            onPressed: _showFilterDialog,
                            tooltip: isThai ? 'ตัวกรอง' : 'Filter',
                            visualDensity: VisualDensity.compact,
                          ),
                          if (hasExtraFilters)
                            Positioned(
                              right: 8,
                              top: 8,
                              child: Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.primary,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Animated Search Bar (only when expanded or active query)
                AnimatedSize(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeInOut,
                  child: (_isSearchExpanded || _searchController.text.isNotEmpty)
                      ? Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                          child: TextField(
                            controller: _searchController,
                            autofocus: true,
                            decoration: InputDecoration(
                              hintText: l10n?.txSearchHint ?? (isThai ? 'ค้นหาบันทึกย่อ หรือ tag...' : 'Search notes or tags...'),
                              prefixIcon: const Icon(Icons.search, size: 20),
                              suffixIcon: _searchController.text.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(Icons.clear, size: 18),
                                      onPressed: () {
                                        _searchController.clear();
                                        _loadTransactions();
                                      },
                                    )
                                  : null,
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            onChanged: _onSearchChanged,
                          ),
                        )
                      : const SizedBox.shrink(),
                ),

                // Active filter chips with real account & category names
                if (hasExtraFilters)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          if (_selectedWorkPeriod != null)
                            InputChip(
                              visualDensity: VisualDensity.compact,
                              avatar: const Icon(Icons.work_history_outlined, size: 15),
                              label: Text(TransactionsDao.formatPeriodToTag(_selectedWorkPeriod!)),
                              onDeleted: () {
                                setState(() => _selectedWorkPeriod = null);
                                _loadTransactions();
                              },
                            ),
                          if (_selectedDateRange != null)
                            InputChip(
                              visualDensity: VisualDensity.compact,
                              label: Text('${DateFormat('d/M').format(_selectedDateRange!.start)} - ${DateFormat('d/M').format(_selectedDateRange!.end)}'),
                              onDeleted: () {
                                setState(() => _selectedDateRange = null);
                                _loadTransactions();
                              },
                            ),
                          if (_selectedAccountId != null)
                            InputChip(
                              visualDensity: VisualDensity.compact,
                              label: Text(
                                _accountsMap[_selectedAccountId]?.name ??
                                    (isThai ? 'บัญชีที่เลือก' : 'Selected Account'),
                              ),
                              onDeleted: () {
                                setState(() => _selectedAccountId = null);
                                _loadTransactions();
                              },
                            ),
                          if (_selectedCategoryId != null)
                            InputChip(
                              visualDensity: VisualDensity.compact,
                              label: Text(
                                _categoriesMap[_selectedCategoryId] != null
                                    ? _categoriesMap[_selectedCategoryId]!.localizedName(context)
                                    : (isThai ? 'หมวดหมู่ที่เลือก' : 'Selected Category'),
                              ),
                              onDeleted: () {
                                setState(() => _selectedCategoryId = null);
                                _loadTransactions();
                              },
                            ),
                        ],
                      ),
                    ),
                  ),

                // Flat Transaction List grouped by date
                Expanded(
                  child: Builder(
                    builder: (context) {
                      if (_isLoading && _transactions == null) {
                        return const Center(child: CircularProgressIndicator());
                      }

                      final transactions = _transactions ?? [];
                      if (transactions.isEmpty) {
                        return Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.receipt_long_outlined, size: 60, color: VaultTheme.mutedText(context)),
                              const SizedBox(height: 12),
                              Text(
                                l10n?.txNoMatchFound ?? (isThai ? 'ไม่พบรายการที่ตรงกับเงื่อนไข' : 'No transactions found'),
                                style: TextStyle(color: VaultTheme.secondaryText(context)),
                              ),
                            ],
                          ),
                        );
                      }

                      final sections = _groupedSections;
                      final hairlineColor = VaultTheme.border(context).withValues(alpha: isDark ? 0.45 : 0.65);

                      return ListView.builder(
                        key: const PageStorageKey('transaction_list_scroll_key'),
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                        itemCount: sections.length,
                        itemBuilder: (context, dateIndex) {
                          final section = sections[dateIndex];
                          final date = section.date;
                          final dayTxs = section.txs;
                          final dailyNetSatang = section.dailyNetSatang;

                          return Padding(
                            padding: EdgeInsets.only(top: dateIndex == 0 ? 4 : 16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          _formatDateHeader(date, isThai, l10n),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: VaultTheme.fontFamily,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 12.5,
                                            color: VaultTheme.secondaryText(context),
                                          ),
                                        ),
                                      ),
                                      if (dailyNetSatang != 0)
                                        Text(
                                          '${dailyNetSatang > 0 ? '+' : ''}${Money(dailyNetSatang).format(symbol: '฿')}',
                                          style: VaultTheme.tabular(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: dailyNetSatang >= 0
                                                ? VaultTheme.positive(context)
                                                : VaultTheme.negative(context),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                Divider(height: 6, thickness: 0.7, color: hairlineColor),
                                ...List.generate(dayTxs.length, (idx) {
                                  final tx = dayTxs[idx];
                                  return Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      _buildTransactionTile(context, tx, isThai, l10n),
                                      if (idx < dayTxs.length - 1)
                                        Divider(
                                          height: 1,
                                          thickness: 0.55,
                                          indent: 48,
                                          color: hairlineColor,
                                        ),
                                    ],
                                  );
                                }),
                              ],
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _typeChip({
    required String label,
    required String? value,
    required Color color,
  }) {
    final isSelected = _selectedType == value;
    final isDark = VaultTheme.isDark(context);
    final bg = isSelected
        ? color
        : color.withValues(alpha: isDark ? 0.14 : 0.08);
    final fg = isSelected
        ? Colors.white
        : (value == null ? VaultTheme.primaryText(context) : color);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () {
          setState(() => _selectedType = value);
          _loadTransactions();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: VaultTheme.fontFamily,
              fontSize: 12.5,
              color: fg,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  String _formatDateHeader(DateTime date, bool isThai, AppLocalizations? l10n) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));

    if (date == today) return l10n?.txToday ?? (isThai ? 'วันนี้' : 'Today');
    if (date == yesterday) return l10n?.txYesterday ?? (isThai ? 'เมื่อวานนี้' : 'Yesterday');
    return DateFormat('d MMMM yyyy', isThai ? 'th_TH' : 'en_US').format(date);
  }

  Widget _buildTransactionTile(
    BuildContext context,
    Transaction tx,
    bool isThai,
    AppLocalizations? l10n,
  ) {
    final isDark = VaultTheme.isDark(context);
    final isExpense = tx.transactionType == 'expense';
    final isIncome = tx.transactionType == 'income';

    final money = Money(tx.amountThbSatang);
    final category = tx.categoryId != null ? _categoriesMap[tx.categoryId] : null;

    final Color transferColor = isDark ? const Color(0xFF93C5FD) : const Color(0xFF1D4ED8);
    final Color amountColor = isExpense
        ? VaultTheme.negative(context)
        : (isIncome ? VaultTheme.positive(context) : transferColor);

    final catColor = CategoryColorHelper.getColor(
      category?.color,
      categoryName: category?.nameTh,
      iconName: category?.icon,
    );

    final Widget leadingWidget;
    if (category != null && category.icon != null && category.icon!.isNotEmpty) {
      leadingWidget = CategoryColorHelper.buildCategorySquircleBadge(
        context,
        icon: category.icon,
        color: catColor,
        size: 36,
        iconSize: 18,
      );
    } else {
      final fallbackColor = isExpense
          ? VaultTheme.negative(context)
          : (isIncome ? VaultTheme.positive(context) : transferColor);
      leadingWidget = Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: fallbackColor.withValues(alpha: isDark ? 0.2 : 0.12),
          borderRadius: BorderRadius.circular(11),
        ),
        alignment: Alignment.center,
        child: Icon(
          isExpense
              ? Icons.arrow_upward_rounded
              : (isIncome ? Icons.arrow_downward_rounded : Icons.swap_horiz_rounded),
          color: fallbackColor,
          size: 18,
        ),
      );
    }

    final categoryLabel = category != null
        ? (isThai ? category.nameTh : (category.nameEn.trim().isNotEmpty ? category.nameEn : category.nameTh))
        : (isExpense
            ? (isThai ? 'รายจ่าย' : 'Expense')
            : (isIncome ? (isThai ? 'รายรับ' : 'Income') : (isThai ? 'โอนเงิน' : 'Transfer')));

    final hasCustomNote = tx.note?.trim().isNotEmpty == true;
    final titleText = hasCustomNote ? tx.note!.trim() : categoryLabel;

    final sourceAcc = tx.sourceAccountId != null ? _accountsMap[tx.sourceAccountId] : null;
    final isCredit = sourceAcc?.accountType == 'credit_card';

    // Theme-aware high-contrast badge colors
    final creditColor = isDark ? Colors.lightBlue.shade300 : Colors.blue.shade700;
    final accruedColor = isDark ? Colors.amber.shade300 : Colors.amber.shade900;
    final arrearsColor = isDark ? Colors.teal.shade300 : Colors.teal.shade800;
    final periodColor = isDark ? Colors.deepPurple.shade200 : Colors.deepPurple.shade700;
    final tagColor = isDark ? Colors.blueGrey.shade200 : Colors.blueGrey.shade700;
    final receiveColor = VaultTheme.positive(context);

    final List<Widget> subBadges = [];

    Widget buildMicroBadge(Color color, String label, {IconData? icon, bool strongBg = false}) {
      final bgAlpha = strongBg ? (isDark ? 0.2 : 0.14) : (isDark ? 0.18 : 0.12);
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
        decoration: BoxDecoration(
          color: color.withValues(alpha: bgAlpha),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 10.5, color: color),
              const SizedBox(width: 3),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: icon != null ? FontWeight.w700 : FontWeight.w600,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (isCredit) {
      subBadges.add(
        buildMicroBadge(
          creditColor,
          sourceAcc?.name ?? (isThai ? 'บัตรเครดิต' : 'Credit'),
          icon: Icons.credit_card_rounded,
        ),
      );
    }

    if (isIncome && tx.workPeriod != null && tx.workPeriod!.trim().isNotEmpty) {
      final periodTag = TransactionsDao.formatPeriodToTag(tx.workPeriod!);
      final parts = tx.workPeriod!.trim().split('-');
      bool isArrears = false;
      if (parts.length == 2) {
        final y = int.tryParse(parts[0]);
        final m = int.tryParse(parts[1]);
        if (y != null && m != null) {
          if (tx.transactionDate.year != y || tx.transactionDate.month != m) {
            isArrears = true;
          }
        }
      }

      if (!tx.isCleared) {
        subBadges.add(
          buildMicroBadge(
            accruedColor,
            'ค้างรับ ($periodTag)',
            icon: Icons.pending_actions_rounded,
            strongBg: true,
          ),
        );
      } else {
        final chipColor = isArrears ? arrearsColor : periodColor;
        subBadges.add(
          buildMicroBadge(
            chipColor,
            isArrears ? 'ตกเบิก ($periodTag)' : periodTag,
            icon: isArrears ? Icons.history_edu_rounded : Icons.label_outline_rounded,
          ),
        );
      }
    } else if (tx.tag != null && tx.tag!.trim().isNotEmpty) {
      final cleanTags = tx.tag!
          .split(',')
          .map((t) => t.trim())
          .where((t) =>
              t.isNotEmpty &&
              !t.startsWith('project:') &&
              !t.startsWith('policy:') &&
              !t.startsWith('deduction:') &&
              !t.startsWith('investment_buy:') &&
              !t.startsWith('investment_sell:') &&
              !t.startsWith('investment_income:') &&
              !t.startsWith('recurring') &&
              !t.startsWith('historical_settle') &&
              !t.startsWith('account_deleted:') &&
              !t.startsWith('debt_payment:'))
          .toList();
      for (final t in cleanTags.take(2)) {
        subBadges.add(buildMicroBadge(tagColor, t));
      }
    }

    final subtitleParts = <String>[];
    if (hasCustomNote && category != null) {
      subtitleParts.add(categoryLabel);
    }
    if (!isCredit && sourceAcc != null && sourceAcc.name.trim().isNotEmpty) {
      subtitleParts.add(sourceAcc.name);
    }
    final subtitleText = subtitleParts.join(' · ');

    final isInvestTrade = InvestmentTxHelper.isInvestmentLinked(tx);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () async {
          if (isInvestTrade) {
            await showInvestmentLinkedTxDialog(
              context,
              tx,
              onDelete: () => _confirmDelete(tx, isThai),
              onReturnedFromPortfolio: () {
                if (mounted) _loadTransactions();
              },
            );
            return;
          }
          final changed = await EditTransactionDialog.show(context, tx);
          if (changed == true && mounted) {
            _loadTransactions();
          }
        },
        onLongPress: () => _showTransactionActionSheet(tx, isThai),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              leadingWidget,
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      titleText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                        color: VaultTheme.primaryText(context),
                      ),
                    ),
                    if (subtitleText.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitleText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: VaultTheme.secondaryText(context),
                        ),
                      ),
                    ],
                    if (subBadges.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: subBadges,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    isExpense
                        ? '-${money.format(symbol: '฿')}'
                        : (isIncome ? '+${money.format(symbol: '฿')}' : money.format(symbol: '฿')),
                    style: VaultTheme.tabular(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: amountColor,
                    ),
                  ),
                  if (tx.feeThbSatang > 0)
                    Text(
                      '${isThai ? "ค่าธรรมเนียม" : "Fee"}: ${Money(tx.feeThbSatang).format(symbol: '฿')}',
                      style: TextStyle(fontSize: 10, color: VaultTheme.secondaryText(context)),
                    ),
                  if (!tx.isCleared && isIncome) ...[
                    const SizedBox(height: 4),
                    InkWell(
                      onTap: () => _showQuickReceiveDialog(tx, isThai),
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                        decoration: BoxDecoration(
                          color: receiveColor.withValues(alpha: isDark ? 0.2 : 0.12),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: receiveColor.withValues(alpha: isDark ? 0.55 : 0.45),
                            width: 0.8,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.check_circle_outline, size: 11, color: receiveColor),
                            const SizedBox(width: 3),
                            Text(
                              l10n?.txReceiveAction ?? (isThai ? 'รับเงิน' : 'Receive'),
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: receiveColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showTransactionActionSheet(Transaction tx, bool isThai) async {
    final l10n = AppLocalizations.of(context);
    final isInvestIncome = InvestmentTxHelper.isInvestmentIncome(tx);
    final isInvestTrade = InvestmentTxHelper.isInvestmentLinked(tx);

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        final isDark = VaultTheme.isDark(ctx);
        final primaryText = VaultTheme.primaryText(ctx);
        final secondaryText = VaultTheme.secondaryText(ctx);
        final accent = VaultTheme.accent(ctx);
        final negative = VaultTheme.negative(ctx);
        final positive = VaultTheme.positive(ctx);

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: VaultTheme.border(ctx).withValues(alpha: isDark ? 0.6 : 0.8),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          tx.note?.isNotEmpty == true ? tx.note! : (isThai ? 'ธุรกรรม' : 'Transaction'),
                          style: TextStyle(
                            fontFamily: VaultTheme.fontFamily,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: primaryText,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '฿${Money(tx.amountThbSatang).format(symbol: "")}',
                        style: VaultTheme.tabular(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: tx.transactionType == 'expense' ? negative : positive,
                        ),
                      ),
                    ],
                  ),
                ),
                Divider(color: VaultTheme.border(ctx).withValues(alpha: isDark ? 0.45 : 0.65)),
                if (!isInvestTrade) ...[
                  ListTile(
                    leading: Icon(Icons.edit_outlined, color: primaryText),
                    title: Text(isThai ? 'แก้ไขรายการ' : 'Edit Transaction'),
                    onTap: () async {
                      Navigator.pop(ctx);
                      final changed = await EditTransactionDialog.show(context, tx);
                      if (changed == true && mounted) {
                        _loadTransactions();
                      }
                    },
                  ),
                  ListTile(
                    leading: Icon(Icons.copy_rounded, color: accent),
                    title: Text(isThai ? 'ทำซ้ำรายการ (Duplicate)' : 'Duplicate Transaction'),
                    onTap: () async {
                      Navigator.pop(ctx);
                      _duplicateTransaction(tx, isThai);
                    },
                  ),
                ] else ...[
                  ListTile(
                    leading: Icon(Icons.open_in_new_rounded, color: accent),
                    title: Text(
                      l10n?.invManageInInvestments ??
                          (isThai ? 'จัดการในหน้าการลงทุน' : 'Manage in Investments'),
                      style: TextStyle(fontWeight: FontWeight.w600, color: primaryText),
                    ),
                    subtitle: Text(
                      isInvestIncome
                          ? (l10n?.invManageDividendHint ??
                              (isThai
                                  ? 'แก้ไขข้อมูลและภาษีได้ที่แท็บปันผล/ดอกเบี้ย'
                                  : 'Edit details and tax in the Dividends tab'))
                          : (l10n?.invManageTradeHint ??
                              (isThai
                                  ? 'ดูและจัดการได้ที่หน้าพอร์ตการลงทุน'
                                  : 'View and manage in your investment portfolio')),
                      style: TextStyle(fontSize: 12, color: secondaryText),
                    ),
                    onTap: () async {
                      Navigator.pop(ctx);
                      await Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => PortfolioScreen(initialTab: isInvestIncome ? 3 : 2),
                        ),
                      );
                      if (mounted) _loadTransactions();
                    },
                  ),
                ],
                ListTile(
                  leading: Icon(Icons.delete_outline, color: negative),
                  title: Text(
                    isThai ? 'ลบรายการ' : 'Delete',
                    style: TextStyle(color: negative, fontWeight: FontWeight.w600),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    _confirmDelete(tx, isThai);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _duplicateTransaction(Transaction tx, bool isThai) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.copy_rounded, color: VaultTheme.accent(ctx), size: 22),
            const SizedBox(width: 8),
            Text(isThai ? 'ทำซ้ำรายการนี้?' : 'Duplicate Transaction?'),
          ],
        ),
        content: Text(
          isThai
              ? 'ต้องการทำซ้ำรายการ "${tx.note?.isNotEmpty == true ? tx.note : (isThai ? "ธุรกรรม" : "Transaction")}" จำนวน ฿${Money(tx.amountThbSatang).format(symbol: "")} โดยบันทึกเป็นรายการของวันนี้หรือไม่?'
              : 'Do you want to duplicate "${tx.note?.isNotEmpty == true ? tx.note : "Transaction"}" (฿${Money(tx.amountThbSatang).format(symbol: "")}) as a new transaction for today?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(isThai ? 'ยกเลิก' : 'Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: VaultTheme.accent(ctx)),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(isThai ? 'ทำซ้ำทันที' : 'Duplicate'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      final newTx = await ref.read(transactionsDaoProvider).duplicateTransaction(tx.id);
      if (newTx != null && mounted) {
        ref.read(transactionsVersionProvider.notifier).state++;
        _loadTransactions();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isThai ? 'ทำซ้ำรายการเรียบร้อยแล้ว' : 'Transaction duplicated successfully'),
            backgroundColor: VaultTheme.positive(context),
            action: SnackBarAction(
              label: isThai ? 'แก้ไข' : 'Edit',
              textColor: Colors.white,
              onPressed: () async {
                final changed = await EditTransactionDialog.show(context, newTx);
                if (changed == true && mounted) {
                  _loadTransactions();
                }
              },
            ),
          ),
        );
      }
    }
  }

  Future<void> _showQuickReceiveDialog(Transaction tx, bool isThai) async {
    final accounts = await ref.read(accountsDaoProvider).getActiveAccounts();
    if (!mounted) return;

    if (accounts.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isThai ? 'กรุณาสร้างบัญชีการเงินก่อนบันทึกรับเงิน' : 'Please create an account first.')),
      );
      return;
    }

    String selectedAccountId = accounts.first.id;
    DateTime receivedDate = DateTime.now();
    final defaultAmountSatang = tx.expectedAmountSatang ?? tx.amountThbSatang;
    final amountController = TextEditingController(
      text: Money(defaultAmountSatang).toDecimal.toStringAsFixed(2),
    );
    final whtController = TextEditingController(
      text: tx.withholdingTaxSatang > 0
          ? Money(tx.withholdingTaxSatang).toDecimal.toStringAsFixed(2)
          : '',
    );

    try {
      await showAdaptiveFormModal<void>(
        context: context,
        builder: (ctx, isBottomSheet) => StatefulBuilder(
          builder: (ctx, setDialogState) {
            final l10n = AppLocalizations.of(ctx);
            final isDark = VaultTheme.isDark(ctx);
            final primaryText = VaultTheme.primaryText(ctx);
            final secondaryText = VaultTheme.secondaryText(ctx);
            final border = VaultTheme.border(ctx);
            final surface = VaultTheme.surface(ctx);
            final surfaceSubtle = VaultTheme.surfaceSubtle(ctx);
            final accent = VaultTheme.accent(ctx);
            final positive = VaultTheme.positive(ctx);

            final grossSatang =
                Money.tryParse(amountController.text.trim().replaceAll(',', ''))?.satang ?? 0;
            final whtSatang =
                Money.tryParse(whtController.text.trim().replaceAll(',', ''))?.satang ?? 0;
            final netSatang = WhtCalculator.computeNetSatang(
              grossSatang: grossSatang,
              whtSatang: whtSatang,
            );

            return AdaptiveFormModalShell(
              isBottomSheet: isBottomSheet,
              title: isThai ? 'บันทึกรับเงินเข้าบัญชี' : 'Record Deposit',
              leadingIcon: Icons.account_balance_wallet,
              accentColor: positive,
              maxDialogWidth: 480,
              body: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    tx.note?.isNotEmpty == true ? tx.note! : (isThai ? 'รายได้ค้างรับ' : 'Income'),
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontWeight: FontWeight.bold,
                      fontSize: 14.5,
                      color: primaryText,
                    ),
                  ),
                  if (tx.workPeriod != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        '${isThai ? "รอบการทำงาน" : "Period"}: ${TransactionsDao.formatPeriodToTag(tx.workPeriod!)}',
                        style: TextStyle(fontSize: 12, color: secondaryText),
                      ),
                    ),
                  const SizedBox(height: 14),
                  AppDropdownFormField<String>(
                    isExpanded: true,
                    dropdownColor: surface,
                    style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 14),
                    initialValue: selectedAccountId,
                    decoration: AdaptiveFormModalShell.inputDecoration(
                      ctx,
                      labelText: isThai ? 'บัญชีที่เงินเข้า' : 'Target Account',
                    ),
                    items: accounts.map((a) {
                      return DropdownMenuItem(
                        value: a.id,
                        child: Text('${a.name} (${a.currencyCode})', overflow: TextOverflow.ellipsis),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) setDialogState(() => selectedAccountId = val);
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: amountController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*'))],
                    style: VaultTheme.tabular(fontSize: 15, fontWeight: FontWeight.w700, color: primaryText),
                    decoration: AdaptiveFormModalShell.inputDecoration(
                      ctx,
                      labelText: l10n?.whtGrossAmountLabel ??
                          (isThai ? 'จำนวนเงินก่อนหักภาษี (บาท)' : 'Gross Amount (THB)'),
                      prefixText: '฿ ',
                    ),
                    onChanged: (_) => setDialogState(() {}),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('quick_receive_wht_field'),
                    controller: whtController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*'))],
                    style: VaultTheme.tabular(fontSize: 14, fontWeight: FontWeight.w600, color: primaryText),
                    decoration: AdaptiveFormModalShell.inputDecoration(
                      ctx,
                      labelText: l10n?.whtFieldLabel ??
                          (isThai ? 'ภาษีหัก ณ ที่จ่าย (บาท)' : 'Withholding Tax (THB)'),
                      prefixText: '฿ ',
                    ),
                    onChanged: (_) => setDialogState(() {}),
                  ),
                  WhtQuickRateChips(
                    baseSatang: grossSatang,
                    currentWhtSatang: whtSatang,
                    onSelectRate: (_, computedSatang) {
                      whtController.text = Money(computedSatang).toDecimal.toStringAsFixed(2);
                      setDialogState(() {});
                    },
                  ),
                  if (whtSatang > 0 && grossSatang > 0) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                      decoration: BoxDecoration(
                        color: positive.withValues(alpha: isDark ? 0.14 : 0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: positive.withValues(alpha: isDark ? 0.42 : 0.28),
                          width: 0.75,
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              l10n?.whtNetCreditedLabel ??
                                  (isThai ? 'ยอดสุทธิเข้าบัญชีจริง' : 'Net Credited to Account'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: primaryText,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            Money(netSatang).format(symbol: '฿'),
                            style: VaultTheme.tabular(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: positive,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: receivedDate,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2035),
                      );
                      if (picked != null) {
                        setDialogState(() => receivedDate = picked);
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      decoration: BoxDecoration(
                        color: surfaceSubtle.withValues(alpha: isDark ? 0.5 : 0.45),
                        border: Border.all(color: border.withValues(alpha: 0.75), width: 0.8),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.calendar_today, size: 17, color: accent),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${isThai ? 'วันที่เงินเข้าจริง' : 'Deposit Date'}: ${DateFormat('dd/MM/yyyy').format(receivedDate)}',
                              style: TextStyle(fontFamily: VaultTheme.fontFamily, fontSize: 13.5, color: primaryText),
                            ),
                          ),
                          Icon(Icons.chevron_right, size: 18, color: secondaryText),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              footer: AdaptiveFormFooter(
                cancelLabel: isThai ? 'ยกเลิก' : 'Cancel',
                submitLabel: isThai ? 'ยืนยันรับเงิน' : 'Confirm',
                onCancel: () => Navigator.pop(ctx),
                onSubmit: () async {
                  final moneyParsed = Money.tryParse(amountController.text.trim().replaceAll(',', ''));
                  if (moneyParsed == null || moneyParsed.isZero) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      SnackBar(content: Text(isThai ? 'กรุณากรอกจำนวนเงินที่ถูกต้อง' : 'Please enter valid amount.')),
                    );
                    return;
                  }
                  final parsedWht = Money.tryParse(whtController.text.trim().replaceAll(',', ''))?.satang ?? 0;

                  Navigator.pop(ctx);
                  final success = await ref.read(transactionsDaoProvider).markIncomeAsReceived(
                    tx.id,
                    accountId: selectedAccountId,
                    receivedDate: receivedDate,
                    actualAmountSatang: moneyParsed.satang,
                    withholdingTaxSatang: parsedWht,
                  );

                  if (mounted) {
                    if (success) {
                      ref.read(transactionsVersionProvider.notifier).state++;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(isThai ? 'บันทึกรับเงินเข้าบัญชีเรียบร้อย ยอดเงินสดปรับปรุงแล้ว' : 'Income marked as received!'),
                          backgroundColor: VaultTheme.positive(context),
                        ),
                      );
                      _loadTransactions();
                    } else {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(isThai ? 'เกิดข้อผิดพลาดในการบันทึก' : 'Error updating income.')),
                      );
                    }
                  }
                },
              ),
            );
          },
        ),
      );
    } finally {
      amountController.dispose();
      whtController.dispose();
    }
  }

  Future<void> _confirmDelete(Transaction tx, bool isThai) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isThai ? 'ลบรายการ' : 'Delete Transaction'),
        content: Text(isThai
            ? 'คุณต้องการลบรายการนี้ใช่หรือไม่? (การลบจะถูกบันทึกลง Audit Log)'
            : 'Are you sure you want to delete this transaction? (Will be recorded in Audit Log)'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(isThai ? 'ยกเลิก' : 'Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(isThai ? 'ลบรายการ' : 'Delete'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      // Optimistic in-place removal: immediate visual update, no spinner, scroll preserved
      setState(() {
        _transactions?.removeWhere((t) => t.id == tx.id);
        _groupedSections = _buildGroupedSections(_transactions ?? const []);
      });
      await ref.read(transactionsDaoProvider).softDeleteTransaction(tx.id);
      if (mounted) {
        ref.read(transactionsVersionProvider.notifier).state++;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(isThai ? 'ลบรายการเรียบร้อยแล้ว' : 'Transaction deleted')),
        );
      }
    }
  }

  Widget _buildModalTypeChip({
    required String label,
    required String? value,
    required bool isSelected,
    required IconData icon,
    Color? color,
    required VoidCallback onTap,
  }) {
    final chipColor = color ?? Theme.of(context).colorScheme.primary;
    return ChoiceChip(
      avatar: Icon(
        icon,
        size: 15,
        color: isSelected ? Colors.white : chipColor,
      ),
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          color: isSelected ? Colors.white : null,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        ),
      ),
      selected: isSelected,
      onSelected: (_) => onTap(),
      showCheckmark: false,
      selectedColor: chipColor,
      backgroundColor: chipColor.withValues(alpha: 0.08),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    );
  }

  Future<void> _showFilterDialog() async {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final accounts = await ref.read(accountsDaoProvider).getActiveAccounts();
    final categories = await ref.read(categoriesDaoProvider).getActiveCategories();

    if (!mounted) return;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (bottomSheetCtx, setModalState) {
            final activeType = _selectedType;

            // Filter categories according to activeType (Item 4)
            final availableCategories = categories.where((c) {
              if (activeType == null) return true;
              if (activeType == 'transfer') return false;
              return c.categoryType == activeType;
            }).toList();

            return Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(isThai ? 'ตัวกรองข้อมูล' : 'Filter Transactions', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 16),

                  // 1. Transaction Type Selector First! (Item 4)
                  Text(
                    isThai ? '1. เลือกประเภทรายการ' : '1. Transaction Type',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.primary),
                  ),
                  const SizedBox(height: 6),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _buildModalTypeChip(
                          label: isThai ? 'ทั้งหมด' : 'All',
                          value: null,
                          isSelected: _selectedType == null,
                          icon: Icons.list_alt_rounded,
                          onTap: () {
                            setModalState(() {
                              _selectedType = null;
                            });
                          },
                        ),
                        const SizedBox(width: 6),
                        _buildModalTypeChip(
                          label: isThai ? 'รายจ่าย' : 'Expense',
                          value: 'expense',
                          isSelected: _selectedType == 'expense',
                          icon: Icons.arrow_upward_rounded,
                          color: Colors.red,
                          onTap: () {
                            setModalState(() {
                              _selectedType = 'expense';
                              if (_selectedCategoryId != null &&
                                  !categories.any((c) => c.id == _selectedCategoryId && c.categoryType == 'expense')) {
                                _selectedCategoryId = null;
                              }
                            });
                          },
                        ),
                        const SizedBox(width: 6),
                        _buildModalTypeChip(
                          label: isThai ? 'รายรับ' : 'Income',
                          value: 'income',
                          isSelected: _selectedType == 'income',
                          icon: Icons.arrow_downward_rounded,
                          color: Colors.green,
                          onTap: () {
                            setModalState(() {
                              _selectedType = 'income';
                              if (_selectedCategoryId != null &&
                                  !categories.any((c) => c.id == _selectedCategoryId && c.categoryType == 'income')) {
                                _selectedCategoryId = null;
                              }
                            });
                          },
                        ),
                        const SizedBox(width: 6),
                        _buildModalTypeChip(
                          label: isThai ? 'โอนเงิน' : 'Transfer',
                          value: 'transfer',
                          isSelected: _selectedType == 'transfer',
                          icon: Icons.swap_horiz_rounded,
                          color: Colors.blueGrey,
                          onTap: () {
                            setModalState(() {
                              _selectedType = 'transfer';
                              _selectedCategoryId = null;
                            });
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // 2. Category Dropdown filtered by Type! (Item 4)
                  if (activeType == 'transfer')
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.grey.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.info_outline, size: 16, color: Colors.grey.shade600),
                          const SizedBox(width: 8),
                          Text(
                            isThai ? 'รายการโอนเงินไม่มีการจัดหมวดหมู่' : 'Transfers do not have categories',
                            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                          ),
                        ],
                      ),
                    )
                  else
                    AppDropdownFormField<String>(
                      decoration: InputDecoration(
                        labelText: isThai
                            ? (activeType == 'expense'
                                ? '2. เลือกหมวดหมู่รายจ่าย'
                                : (activeType == 'income' ? '2. เลือกหมวดหมู่รายรับ' : '2. เลือกหมวดหมู่'))
                            : '2. Filter by Category',
                        border: const OutlineInputBorder(),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                      initialValue: availableCategories.any((c) => c.id == _selectedCategoryId) ? _selectedCategoryId : null,
                      items: [
                        DropdownMenuItem(
                          value: null,
                          child: Text(isThai
                              ? (activeType == null ? 'ทุกหมวดหมู่' : 'ทุกหมวดในประเภทนี้')
                              : 'All Categories'),
                        ),
                        ...availableCategories.map((c) => DropdownMenuItem(value: c.id, child: Text(c.localizedName(context)))),
                      ],
                      onChanged: (val) => setModalState(() => _selectedCategoryId = val),
                    ),
                  const SizedBox(height: 12),

                  // 3. Account dropdown
                  AppDropdownFormField<String>(
                    decoration: InputDecoration(
                      labelText: isThai ? '3. กรองตามบัญชี' : '3. Filter by Account',
                      border: const OutlineInputBorder(),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                    initialValue: _selectedAccountId,
                    items: [
                      DropdownMenuItem(value: null, child: Text(isThai ? 'ทุกบัญชี' : 'All Accounts')),
                      ...accounts.map((a) => DropdownMenuItem(value: a.id, child: Text(a.name))),
                    ],
                    onChanged: (val) => setModalState(() => _selectedAccountId = val),
                  ),
                  const SizedBox(height: 12),

                  // 4. Date range picker
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.date_range),
                    title: Text(
                      _selectedDateRange == null
                          ? (isThai ? 'เลือกช่วงวันที่' : 'Select Date Range')
                          : '${DateFormat('d/M/y').format(_selectedDateRange!.start)} - ${DateFormat('d/M/y').format(_selectedDateRange!.end)}',
                    ),
                    trailing: _selectedDateRange != null
                        ? IconButton(
                            icon: const Icon(Icons.close, size: 18),
                            onPressed: () => setModalState(() => _selectedDateRange = null),
                          )
                        : null,
                    onTap: () async {
                      final picked = await showDateRangePicker(
                        context: context,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2030),
                        initialDateRange: _selectedDateRange,
                      );
                      if (picked != null) {
                        setModalState(() => _selectedDateRange = picked);
                      }
                    },
                  ),
                  const SizedBox(height: 16),

                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () {
                            setModalState(() {
                              _selectedDateRange = null;
                              _selectedAccountId = null;
                              _selectedCategoryId = null;
                              _selectedType = null;
                            });
                            setState(() {});
                            _loadTransactions();
                          },
                          child: Text(isThai ? 'ล้างตัวกรองทั้งหมด' : 'Clear Filters'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            setState(() {});
                            _loadTransactions();
                          },
                          child: const Text('นำไปใช้'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
