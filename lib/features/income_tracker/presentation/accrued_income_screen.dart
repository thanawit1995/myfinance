import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import 'package:drift/drift.dart' as drift;

import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/database/daos/transactions_dao.dart';
import '../../../../core/money/money.dart';
import '../../../../core/money/wht_calculator.dart';
import '../../../../core/theme/vault_theme.dart';
import '../../../../core/widgets/adaptive_form_modal.dart';
import '../../../../core/widgets/wht_quick_rate_chips.dart';
import '../../../../core/tax/income_tax_classifier.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../core/widgets/app_dropdown.dart';

class AccruedIncomeScreen extends ConsumerStatefulWidget {
  const AccruedIncomeScreen({super.key});

  @override
  ConsumerState<AccruedIncomeScreen> createState() => _AccruedIncomeScreenState();
}

class _AccruedIncomeScreenState extends ConsumerState<AccruedIncomeScreen> {
  final _searchController = TextEditingController();
  late final Stream<List<Transaction>> _accruedStream;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _accruedStream = ref.read(transactionsDaoProvider).watchAccruedIncomes();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(transactionsDaoProvider).autoTagExistingAccruedIncomes();
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _formatWorkPeriod(String? period) {
    if (period == null || period.trim().isEmpty) {
      return 'ไม่ระบุรอบเดือน (Unspecified Period)';
    }
    final parts = period.trim().split('-');
    if (parts.length == 2) {
      final year = int.tryParse(parts[0]);
      final month = int.tryParse(parts[1]);
      if (year != null && month != null && month >= 1 && month <= 12) {
        const thaiMonths = [
          'มกราคม', 'กุมภาพันธ์', 'มีนาคม', 'เมษายน', 'พฤษภาคม', 'มิถุนายน',
          'กรกฎาคม', 'สิงหาคม', 'กันยายน', 'ตุลาคม', 'พฤศจิกายน', 'ธันวาคม'
        ];
        return '${thaiMonths[month - 1]} $year';
      }
    }
    return period;
  }

  Color _pendingAmberColor(BuildContext context) {
    return VaultTheme.isDark(context)
        ? const Color(0xFFFBBF24)
        : Colors.amber.shade800;
  }

  @override
  Widget build(BuildContext context) {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final isDark = VaultTheme.isDark(context);
    final bg = VaultTheme.background(context);
    final surface = VaultTheme.surface(context);
    final border = VaultTheme.border(context);
    final primaryText = VaultTheme.primaryText(context);
    final accent = VaultTheme.accent(context);
    final hairlineColor = border.withValues(alpha: isDark ? 0.45 : 0.7);

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: surface,
        foregroundColor: primaryText,
        title: Text(
          isThai ? 'ติดตามรายได้ค้างรับ & เงินตกเบิก' : 'Accrued Income & Arrears Tracker',
          maxLines: 2,
          softWrap: true,
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 16,
            fontWeight: FontWeight.w700,
            height: 1.2,
            color: primaryText,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_circle_outline),
            tooltip: isThai ? 'บันทึกรายได้ค้างรับใหม่' : 'Add Accrued Income',
            color: accent,
            onPressed: () => _showAddAccruedIncomeDialog(context),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, thickness: 0.6, color: hairlineColor),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: StreamBuilder<List<Transaction>>(
              stream: _accruedStream,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
                  return Center(
                    child: CircularProgressIndicator(color: accent),
                  );
                }

                if (snapshot.hasError) {
                  return Center(
                    child: Text(
                      'เกิดข้อผิดพลาด: ${snapshot.error}',
                      style: TextStyle(color: VaultTheme.negative(context)),
                    ),
                  );
                }

                final allItems = snapshot.data ?? [];

                final items = allItems.where((tx) {
                  if (_searchQuery.isEmpty) return true;
                  final q = _searchQuery.toLowerCase();
                  final note = (tx.note ?? '').toLowerCase();
                  final tag = (tx.tag ?? '').toLowerCase();
                  final period = (tx.workPeriod ?? '').toLowerCase();
                  return note.contains(q) || tag.contains(q) || period.contains(q);
                }).toList();

                final totalPendingSatang = allItems.fold<int>(
                  0,
                  (sum, tx) => sum + (tx.expectedAmountSatang ?? tx.amountThbSatang),
                );

                final grouped = <String, List<Transaction>>{};
                for (final tx in items) {
                  final period = tx.workPeriod ?? '';
                  grouped.putIfAbsent(period, () => []).add(tx);
                }

                final sortedPeriods = grouped.keys.toList()
                  ..sort((a, b) => b.compareTo(a));

                return Column(
                  children: [
                    _buildSummaryHeader(
                      context,
                      totalPendingSatang: totalPendingSatang,
                      totalItemsCount: allItems.length,
                      pendingMonthsCount: grouped.keys.where((k) => k.isNotEmpty).length,
                      isThai: isThai,
                    ),

                    // Search Filter Bar
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      child: TextField(
                        controller: _searchController,
                        style: TextStyle(
                          fontFamily: VaultTheme.fontFamily,
                          fontSize: 13.5,
                          color: primaryText,
                        ),
                        decoration: AdaptiveFormModalShell.inputDecoration(
                          context,
                          labelText: isThai
                              ? 'ค้นหาชื่อรายการ, ค่าเวร, รอบเดือน...'
                              : 'Search item, shift, period...',
                          prefixIcon: Icon(Icons.search, size: 19, color: VaultTheme.mutedText(context)),
                          suffixIcon: _searchController.text.isNotEmpty
                              ? IconButton(
                                  icon: Icon(Icons.clear, size: 18, color: VaultTheme.mutedText(context)),
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() => _searchQuery = '');
                                  },
                                )
                              : null,
                        ),
                        onChanged: (val) => setState(() => _searchQuery = val.trim()),
                      ),
                    ),

                    // List of Accrued Incomes
                    Expanded(
                      child: items.isEmpty
                          ? _buildEmptyState(context, isThai)
                          : ListView.builder(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              itemCount: sortedPeriods.length,
                              itemBuilder: (context, index) {
                                final periodKey = sortedPeriods[index];
                                final periodItems = grouped[periodKey]!;
                                return _buildPeriodSection(
                                  context,
                                  periodKey: periodKey,
                                  items: periodItems,
                                  isThai: isThai,
                                );
                              },
                            ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryHeader(
    BuildContext context, {
    required int totalPendingSatang,
    required int totalItemsCount,
    required int pendingMonthsCount,
    required bool isThai,
  }) {
    final isDark = VaultTheme.isDark(context);
    final currencyText = Money.fromSatang(totalPendingSatang).format();
    final pendingCol = _pendingAmberColor(context);
    final positive = VaultTheme.positive(context);
    final highlightColor = totalItemsCount > 0 ? pendingCol : positive;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: VaultTheme.surfaceSubtle(context).withValues(alpha: isDark ? 0.55 : 0.45),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: highlightColor.withValues(alpha: isDark ? 0.35 : 0.28),
          width: 0.75,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.pending_actions_rounded, color: highlightColor, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isThai ? 'ยอดเงินค้างรับทั้งหมด' : 'Total Pending Income',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: VaultTheme.secondaryText(context),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: highlightColor.withValues(alpha: isDark ? 0.2 : 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  totalItemsCount > 0
                      ? (isThai ? 'ค้างจ่าย $pendingMonthsCount รอบเดือน' : '$pendingMonthsCount months pending')
                      : (isThai ? 'รับครบถ้วน' : 'All cleared'),
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: highlightColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            alignment: Alignment.centerLeft,
            fit: BoxFit.scaleDown,
            child: Text(
              currencyText,
              style: VaultTheme.tabular(
                fontSize: 27,
                fontWeight: FontWeight.w800,
                color: highlightColor,
                letterSpacing: 0.3,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            isThai
                ? 'ยอดเงินยังไม่รวมในยอดเงินสดคงเหลือ จนกว่าจะบันทึกรับเงินจริง'
                : 'Not counted in cash balance until marked as received.',
            style: TextStyle(
              fontFamily: VaultTheme.fontFamily,
              fontSize: 11.5,
              color: VaultTheme.secondaryText(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPeriodSection(
    BuildContext context, {
    required String periodKey,
    required List<Transaction> items,
    required bool isThai,
  }) {
    final isDark = VaultTheme.isDark(context);
    final hairlineColor = VaultTheme.border(context).withValues(alpha: isDark ? 0.45 : 0.7);
    final periodSatang = items.fold<int>(
      0,
      (sum, tx) => sum + (tx.expectedAmountSatang ?? tx.amountThbSatang),
    );
    final periodFormatted = Money.fromSatang(periodSatang).format();
    final periodTitle = _formatWorkPeriod(periodKey);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 6),
          child: Row(
            children: [
              Icon(Icons.calendar_month_outlined, size: 18, color: VaultTheme.accent(context)),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      periodTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: VaultTheme.primaryText(context),
                      ),
                    ),
                    Text(
                      '${items.length} ${isThai ? "รายการ" : "items"} • $periodFormatted',
                      style: VaultTheme.tabular(
                        fontSize: 12,
                        color: VaultTheme.secondaryText(context),
                      ),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                icon: const Icon(Icons.done_all, size: 16),
                label: Text(isThai ? 'รับทั้งรอบ' : 'Receive All', style: const TextStyle(fontSize: 12)),
                style: TextButton.styleFrom(
                  foregroundColor: VaultTheme.positive(context),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                ),
                onPressed: () => _showBatchReceiveDialog(context, periodTitle, items, isThai),
              ),
            ],
          ),
        ),
        Divider(height: 1, thickness: 0.7, color: hairlineColor),
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: items.length,
          separatorBuilder: (_, _) => Divider(height: 1, thickness: 0.6, color: hairlineColor),
          itemBuilder: (context, idx) => _buildTransactionRow(context, items[idx], isThai),
        ),
        const SizedBox(height: 10),
      ],
    );
  }

  Widget _buildTransactionRow(BuildContext context, Transaction tx, bool isThai) {
    final isDark = VaultTheme.isDark(context);
    final expectedSatang = tx.expectedAmountSatang ?? tx.amountThbSatang;
    final amountText = Money.fromSatang(expectedSatang).format();
    final dateFormat = DateFormat('dd/MM/yyyy');
    final title = tx.note?.isNotEmpty == true ? tx.note! : (isThai ? 'รายได้แพทย์ค้างรับ' : 'Accrued Income');
    final pendingCol = _pendingAmberColor(context);
    final positive = VaultTheme.positive(context);
    final negative = VaultTheme.negative(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final mutedText = VaultTheme.mutedText(context);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: pendingCol.withValues(alpha: isDark ? 0.18 : 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.schedule_rounded, color: pendingCol, size: 18),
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
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                    color: VaultTheme.primaryText(context),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Builder(
                      builder: (context) {
                        if (tx.tag == null || tx.tag!.trim().isEmpty) return const SizedBox.shrink();
                        final cleanTags = tx.tag!
                            .split(',')
                            .map((t) => t.trim())
                            .where((t) =>
                                !t.startsWith('project:') &&
                                !t.startsWith('policy:') &&
                                !t.startsWith('deduction:') &&
                                !t.startsWith('investment_') &&
                                !t.startsWith('recurring') &&
                                !t.startsWith('historical_settle') &&
                                !t.startsWith('account_deleted:') &&
                                !t.startsWith('debt_payment:') &&
                                !t.startsWith('รายได้ ') &&
                                !t.startsWith('รายได้รอบ '))
                            .toList();
                        if (cleanTags.isEmpty) return const SizedBox.shrink();
                        return Flexible(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  cleanTags.join(', '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 11, color: secondaryText),
                                ),
                              ),
                              const SizedBox(width: 5),
                              Text('•', style: TextStyle(fontSize: 11, color: mutedText)),
                              const SizedBox(width: 5),
                            ],
                          ),
                        );
                      },
                    ),
                    Text(
                      dateFormat.format(tx.transactionDate),
                      style: TextStyle(fontSize: 11, color: secondaryText),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                amountText,
                style: VaultTheme.tabular(
                  fontWeight: FontWeight.bold,
                  fontSize: 13.5,
                  color: pendingCol,
                ),
              ),
              const SizedBox(height: 4),
              InkWell(
                onTap: () => _showMarkReceivedDialog(context, tx, isThai),
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: positive.withValues(alpha: isDark ? 0.18 : 0.12),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: positive.withValues(alpha: 0.35)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check_circle_rounded, size: 13, color: positive),
                      const SizedBox(width: 4),
                      Text(
                        isThai ? 'รับแล้ว' : 'Received',
                        style: TextStyle(
                          fontFamily: VaultTheme.fontFamily,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: positive,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          PopupMenuButton<String>(
            padding: EdgeInsets.zero,
            popUpAnimationStyle: const AnimationStyle(
              curve: Curves.easeOutCubic,
              reverseCurve: Curves.easeInCubic,
              duration: Duration(milliseconds: 200),
              reverseDuration: Duration(milliseconds: 150),
            ),
            child: SizedBox(
              width: 24,
              height: 24,
              child: Center(
                child: Icon(Icons.more_vert, size: 18, color: mutedText),
              ),
            ),
            onSelected: (action) async {
              if (action == 'delete') {
                final confirm = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: Text(isThai ? 'ลบรายการค้างรับ?' : 'Delete Item?'),
                    content: Text(isThai ? 'คุณต้องการลบรายการนี้ใช่หรือไม่' : 'Do you want to delete this accrued item?'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(isThai ? 'ยกเลิก' : 'Cancel')),
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: Text(isThai ? 'ลบ' : 'Delete', style: TextStyle(color: negative)),
                      ),
                    ],
                  ),
                );
                if (confirm == true && context.mounted) {
                  await ref.read(transactionsDaoProvider).softDeleteTransaction(tx.id);
                  if (mounted) {
                    ref.read(transactionsVersionProvider.notifier).state++;
                  }
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(isThai ? 'ลบรายการแล้ว' : 'Item deleted')),
                    );
                  }
                }
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'delete',
                child: Row(
                  children: [
                    Icon(Icons.delete_outline, size: 18, color: negative),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        isThai ? 'ลบรายการ' : 'Delete',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: negative, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, bool isThai) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: VaultTheme.positive(context).withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.verified_rounded, size: 48, color: VaultTheme.positive(context)),
            ),
            const SizedBox(height: 16),
            Text(
              isThai ? 'ไม่มีรายได้ค้างรับ' : 'No Accrued Incomes',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              isThai
                  ? 'ทุกรายการค่าเวรและเงินสนับสนุนได้รับเงินเข้าบัญชีครบถ้วนแล้ว 🎉'
                  : 'All medical fees and allowances have been received.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: VaultTheme.secondaryText(context)),
            ),
          ],
        ),
      ),
    );
  }

  // --- Dialogs ---

  /// Dialog บันทึกรับเงินเข้าบัญชี (รายตัว)
  Future<void> _showMarkReceivedDialog(BuildContext context, Transaction tx, bool isThai) async {
    final accounts = await ref.read(accountsDaoProvider).getActiveAccounts();
    if (!context.mounted) return;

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
                        '${isThai ? "รอบการทำงาน" : "Period"}: ${_formatWorkPeriod(tx.workPeriod)}',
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
                    key: const Key('accrued_receive_wht_field'),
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
                        lastDate: DateTime.now().add(const Duration(days: 365)),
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
                  final actualSatang = moneyParsed != null ? moneyParsed.satang : tx.amountThbSatang;
                  final parsedWht = Money.tryParse(whtController.text.trim().replaceAll(',', ''))?.satang ?? 0;

                  await ref.read(transactionsDaoProvider).markIncomeAsReceived(
                    tx.id,
                    accountId: selectedAccountId,
                    receivedDate: receivedDate,
                    actualAmountSatang: actualSatang,
                    withholdingTaxSatang: parsedWht,
                  );
                  ref.read(transactionsVersionProvider.notifier).state++;

                  if (ctx.mounted) Navigator.pop(ctx);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(isThai ? 'บันทึกรับเงินเข้าบัญชีเรียบร้อย ยอดเงินสดปรับปรุงแล้ว' : 'Income marked as received!'),
                        backgroundColor: VaultTheme.positive(context),
                      ),
                    );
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

  /// Dialog บันทึกรับเงินทั้งรอบเดือน (Batch)
  Future<void> _showBatchReceiveDialog(
    BuildContext context,
    String periodTitle,
    List<Transaction> items,
    bool isThai,
  ) async {
    final accounts = await ref.read(accountsDaoProvider).getActiveAccounts();
    if (!context.mounted) return;

    if (accounts.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isThai ? 'กรุณาสร้างบัญชีการเงินก่อนบันทึกรับเงิน' : 'Please create an account first.')),
      );
      return;
    }

    String selectedAccountId = accounts.first.id;
    DateTime receivedDate = DateTime.now();
    int? selectedBatchWhtRate; // null = keep existing / 0%, or 5/7/10

    final totalSatang = items.fold<int>(0, (sum, t) => sum + (t.expectedAmountSatang ?? t.amountThbSatang));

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

          final totalWhtSatang = items.fold<int>(0, (sum, item) {
            final itemAmount = item.expectedAmountSatang ?? item.amountThbSatang;
            if (selectedBatchWhtRate != null) {
              return sum +
                  WhtCalculator.computeWhtSatang(
                    baseSatang: itemAmount,
                    ratePercent: selectedBatchWhtRate!,
                  );
            }
            return sum + item.withholdingTaxSatang;
          });
          final netTotalSatang = WhtCalculator.computeNetSatang(
            grossSatang: totalSatang,
            whtSatang: totalWhtSatang,
          );

          return AdaptiveFormModalShell(
            isBottomSheet: isBottomSheet,
            title: isThai ? 'รับเงินทั้งรอบเดือน' : 'Receive Whole Period',
            leadingIcon: Icons.done_all_rounded,
            accentColor: positive,
            maxDialogWidth: 480,
            body: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'รอบ: $periodTitle',
                  style: TextStyle(fontFamily: VaultTheme.fontFamily, fontWeight: FontWeight.bold, fontSize: 13.5, color: primaryText),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: positive.withValues(alpha: isDark ? 0.14 : 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: positive.withValues(alpha: isDark ? 0.42 : 0.28),
                      width: 0.75,
                    ),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${l10n?.whtBatchGrossTotal ?? (isThai ? 'ยอดรวมก่อนหัก' : 'Gross Total')} (${items.length} ${isThai ? 'รายการ' : 'items'})',
                              style: TextStyle(fontSize: 12, color: secondaryText),
                            ),
                          ),
                          Text(
                            Money.fromSatang(totalSatang).format(),
                            style: VaultTheme.tabular(fontSize: 12.5, fontWeight: FontWeight.w600, color: primaryText),
                          ),
                        ],
                      ),
                      if (totalWhtSatang > 0) ...[
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                l10n?.whtBatchTotal ?? (isThai ? 'รวมภาษีหัก ณ ที่จ่าย' : 'Total WHT'),
                                style: TextStyle(fontSize: 12, color: secondaryText),
                              ),
                            ),
                            Text(
                              '-${Money.fromSatang(totalWhtSatang).format()}',
                              style: VaultTheme.tabular(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: isDark ? const Color(0xFFFBBF24) : Colors.orange.shade800,
                              ),
                            ),
                          ],
                        ),
                      ],
                      Divider(height: 12, thickness: 0.6, color: border.withValues(alpha: 0.5)),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              l10n?.whtNetCreditedLabel ?? (isThai ? 'ยอดสุทธิเข้าบัญชีจริง' : 'Net Credited'),
                              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: primaryText),
                            ),
                          ),
                          Text(
                            Money.fromSatang(netTotalSatang).format(),
                            style: VaultTheme.tabular(fontSize: 14, fontWeight: FontWeight.w800, color: positive),
                          ),
                        ],
                      ),
                    ],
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
                Text(
                  l10n?.whtBatchRateLabel ?? (isThai ? 'ภาษีหัก ณ ที่จ่ายทั้งรอบ' : 'Batch Withholding Tax'),
                  style: TextStyle(fontFamily: VaultTheme.fontFamily, fontSize: 12, fontWeight: FontWeight.w600, color: secondaryText),
                ),
                WhtQuickRateChips(
                  baseSatang: totalSatang,
                  currentWhtSatang: selectedBatchWhtRate == null
                      ? 0
                      : WhtCalculator.computeWhtSatang(
                          baseSatang: totalSatang,
                          ratePercent: selectedBatchWhtRate!,
                        ),
                  showClearChip: true,
                  showLabel: false,
                  onClear: () => setDialogState(() => selectedBatchWhtRate = 0),
                  onSelectRate: (rate, _) => setDialogState(() => selectedBatchWhtRate = rate),
                ),
                const SizedBox(height: 12),
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: receivedDate,
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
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
              submitLabel: isThai ? 'ยืนยันรับทั้งหมด' : 'Receive All',
              onCancel: () => Navigator.pop(ctx),
              onSubmit: () async {
                final txDao = ref.read(transactionsDaoProvider);
                for (final item in items) {
                  final itemAmount = item.expectedAmountSatang ?? item.amountThbSatang;
                  final int? itemWht = selectedBatchWhtRate != null
                      ? WhtCalculator.computeWhtSatang(
                          baseSatang: itemAmount,
                          ratePercent: selectedBatchWhtRate!,
                        )
                      : null;
                  await txDao.markIncomeAsReceived(
                    item.id,
                    accountId: selectedAccountId,
                    receivedDate: receivedDate,
                    actualAmountSatang: itemAmount,
                    withholdingTaxSatang: itemWht,
                  );
                }
                ref.read(transactionsVersionProvider.notifier).state++;
                if (ctx.mounted) Navigator.pop(ctx);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(isThai ? 'บันทึกรับเงินทั้งรอบเรียบร้อยแล้ว' : 'All items in period received!'),
                      backgroundColor: VaultTheme.positive(context),
                    ),
                  );
                }
              },
            ),
          );
        },
      ),
    );
  }

  /// Dialog เพิ่มรายได้ค้างรับด้วยตนเอง
  Future<void> _showAddAccruedIncomeDialog(BuildContext context) async {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final categories = await ref.read(categoriesDaoProvider).getActiveCategories('income');
    final accounts = await ref.read(accountsDaoProvider).getActiveAccounts();
    if (!context.mounted) return;

    final nameController = TextEditingController();
    final amountController = TextEditingController();
    final tagController = TextEditingController();
    final now = DateTime.now();
    String period = '${now.year}-${now.month.toString().padLeft(2, '0')}';
    String? selectedCategoryId = categories.isNotEmpty ? categories.first.id : null;
    String? selectedAccountId = accounts.isNotEmpty ? accounts.first.id : null;
    String selectedTaxType = '40(1)';
    bool isRecurring = false;
    int recurringDayOfMonth = 25;

    void updateInferredTax(String inputName, String? catId, void Function(void Function()) setDialogState) {
      final cat = categories.where((c) => c.id == catId).firstOrNull;
      final combined = '$inputName ${cat?.nameTh ?? ""} ${cat?.nameEn ?? ""}';
      final inferred = IncomeTaxClassifier.classify(
        name: combined,
        date: now,
        amountSatang: 100000,
      );
      setDialogState(() {
        if (inferred.taxCategory == '40_1') {
          selectedTaxType = '40(1)';
        } else if (inferred.taxCategory == '40_2') {
          selectedTaxType = '40(2)';
        } else if (inferred.taxCategory == 'non_taxable') {
          selectedTaxType = 'non_taxable';
        }
      });
    }

    try {
      await showAdaptiveFormModal<void>(
        context: context,
        builder: (ctx, isBottomSheet) => StatefulBuilder(
          builder: (ctx, setDialogState) {
          final isDark = VaultTheme.isDark(ctx);
          final primaryText = VaultTheme.primaryText(ctx);
          final secondaryText = VaultTheme.secondaryText(ctx);
          final border = VaultTheme.border(ctx);
          final surface = VaultTheme.surface(ctx);
          final surfaceSubtle = VaultTheme.surfaceSubtle(ctx);
          final accent = VaultTheme.accent(ctx);

          return AdaptiveFormModalShell(
            isBottomSheet: isBottomSheet,
            title: isThai ? 'เพิ่มรายได้ค้างรับ / ค่าเวร' : 'Add Accrued Income',
            leadingIcon: Icons.pending_actions_rounded,
            maxDialogWidth: 520,
            body: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: nameController,
                  style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 14),
                  decoration: AdaptiveFormModalShell.inputDecoration(
                    ctx,
                    labelText: isThai ? 'ชื่อรายการ *' : 'Title *',
                    hintText: isThai ? 'เช่น ค่าเวร รพ.ศูนย์, เวรเหมา 1หมื่น' : 'e.g. On-duty shift',
                  ),
                  onChanged: (val) => updateInferredTax(val, selectedCategoryId, setDialogState),
                ),
                const SizedBox(height: 12),

                TextField(
                  controller: amountController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  style: VaultTheme.tabular(fontSize: 15, fontWeight: FontWeight.w700, color: primaryText),
                  decoration: AdaptiveFormModalShell.inputDecoration(
                    ctx,
                    labelText: isThai ? 'จำนวนเงินคาดหวัง (บาท) *' : 'Expected Amount (THB) *',
                    prefixText: '฿ ',
                  ),
                ),
                const SizedBox(height: 12),

                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: DateTime(
                        int.parse(period.split('-')[0]),
                        int.parse(period.split('-')[1]),
                      ),
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2035),
                    );
                    if (picked != null) {
                      setDialogState(() {
                        period = '${picked.year}-${picked.month.toString().padLeft(2, '0')}';
                      });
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
                        Icon(Icons.edit_calendar, size: 18, color: accent),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isThai ? 'รอบเดือนทำงาน' : 'Work Period',
                                style: TextStyle(fontSize: 11, color: secondaryText),
                              ),
                              Text(
                                _formatWorkPeriod(period),
                                style: TextStyle(
                                  fontFamily: VaultTheme.fontFamily,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: primaryText,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right, size: 18, color: secondaryText),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                AppDropdownFormField<String>(
                  key: ValueKey('tax_$selectedTaxType'),
                  isExpanded: true,
                  dropdownColor: surface,
                  style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 13.5),
                  initialValue: selectedTaxType,
                  decoration: AdaptiveFormModalShell.inputDecoration(
                    ctx,
                    labelText: isThai ? 'ประเภทเงินได้พึงประเมิน (ปรับได้)' : 'Tax Category',
                  ),
                  items: const [
                    DropdownMenuItem(value: '40(1)', child: Text('40(1) เงินเดือน / พตส. / ไม่ทำเวชฯ', overflow: TextOverflow.ellipsis)),
                    DropdownMenuItem(value: '40(2)', child: Text('40(2) ค่าเวรเหมา / รายชั่วโมง / เบี้ยเลี้ยง', overflow: TextOverflow.ellipsis)),
                    DropdownMenuItem(value: '40(6)', child: Text('40(6) ค่าแพทย์อิสระ / DF', overflow: TextOverflow.ellipsis)),
                    DropdownMenuItem(value: 'non_taxable', child: Text('ยกเว้นภาษี (Non-taxable / Top up)', overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (val) {
                    if (val != null) setDialogState(() => selectedTaxType = val);
                  },
                ),
                const SizedBox(height: 12),

                if (categories.isNotEmpty) ...[
                  AppDropdownFormField<String>(
                    isExpanded: true,
                    dropdownColor: surface,
                    style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 14),
                    initialValue: selectedCategoryId,
                    decoration: AdaptiveFormModalShell.inputDecoration(
                      ctx,
                      labelText: isThai ? 'หมวดหมู่' : 'Category',
                    ),
                    items: categories.map((c) {
                      return DropdownMenuItem(
                        value: c.id,
                        child: Text(c.nameTh, overflow: TextOverflow.ellipsis),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) {
                        selectedCategoryId = val;
                        updateInferredTax(nameController.text, val, setDialogState);
                      }
                    },
                  ),
                  const SizedBox(height: 8),
                ],

                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  activeColor: accent,
                  title: Text(
                    isThai ? 'ตั้งเป็นรายการเกิดซ้ำประจำเดือน (Recurring)' : 'Repeat monthly (Recurring)',
                    style: TextStyle(fontFamily: VaultTheme.fontFamily, fontSize: 13, fontWeight: FontWeight.w600, color: primaryText),
                  ),
                  subtitle: Text(
                    isThai ? 'สร้างรายการค้างรับอัตโนมัติในทุกๆ เดือน' : 'Automatically create accrued item monthly',
                    style: TextStyle(fontFamily: VaultTheme.fontFamily, fontSize: 11, color: secondaryText),
                  ),
                  value: isRecurring,
                  onChanged: (val) => setDialogState(() => isRecurring = val ?? false),
                ),
                if (isRecurring)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      children: [
                        Text(
                          isThai ? 'รอบวันที่เงินมักจะออก:' : 'Target day of month:',
                          style: TextStyle(fontSize: 12, color: secondaryText),
                        ),
                        const SizedBox(width: 8),
                        AppDropdownButton<int>(
                          value: recurringDayOfMonth,
                          dropdownColor: surface,
                          style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 13),
                          items: List.generate(31, (i) => i + 1)
                              .map((d) => DropdownMenuItem(value: d, child: Text('วันที่ $d')))
                              .toList(),
                          onChanged: (d) {
                            if (d != null) setDialogState(() => recurringDayOfMonth = d);
                          },
                        ),
                      ],
                    ),
                  ),

                TextField(
                  controller: tagController,
                  style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 14),
                  decoration: AdaptiveFormModalShell.inputDecoration(
                    ctx,
                    labelText: isThai ? 'แท็ก / ป้ายกำกับ' : 'Tag',
                    hintText: isThai ? 'เช่น ค่าเวร รพ.ศูนย์, เวรบ่ายดึก' : 'e.g. Hospital shift',
                  ),
                ),
              ],
            ),
            footer: AdaptiveFormFooter(
              cancelLabel: isThai ? 'ยกเลิก' : 'Cancel',
              submitLabel: isThai ? 'บันทึก' : 'Save',
              onCancel: () => Navigator.pop(ctx),
              onSubmit: () async {
                final name = nameController.text.trim();
                final moneyParsed = Money.tryParse(amountController.text.trim().replaceAll(',', ''));
                if (name.isEmpty || moneyParsed == null || moneyParsed.isZero) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(content: Text(isThai ? 'กรุณากรอกชื่อและจำนวนเงินที่ถูกต้อง' : 'Please enter valid name and amount.')),
                  );
                  return;
                }

                final defaultAccId = selectedAccountId ?? (accounts.isNotEmpty ? accounts.first.id : 'default');
                final txDao = ref.read(transactionsDaoProvider);
                final txId = const Uuid().v4();
                final nowTime = DateTime.now();

                final userTag = tagController.text.trim();
                final periodTag = TransactionsDao.formatPeriodToTag(period);
                final effectiveTag = userTag.isEmpty
                    ? periodTag
                    : (userTag.contains(periodTag) ? userTag : '$userTag, $periodTag');

                await txDao.insertTransaction(
                  TransactionsCompanion.insert(
                    id: txId,
                    transactionType: 'income',
                    sourceAccountId: const drift.Value(null),
                    categoryId: drift.Value(selectedCategoryId),
                    amountOriginalSatang: moneyParsed.satang,
                    amountThbSatang: moneyParsed.satang,
                    currencyCode: 'THB',
                    fxRate: const drift.Value('1.0'),
                    feeThbSatang: const drift.Value(0),
                    taxCategory: drift.Value(selectedTaxType),
                    withholdingTaxSatang: const drift.Value(0),
                    transactionDate: nowTime,
                    workPeriod: drift.Value(period),
                    expectedAmountSatang: drift.Value(moneyParsed.satang),
                    isCleared: const drift.Value(false),
                    note: drift.Value(name),
                    tag: drift.Value(effectiveTag),
                    createdAt: nowTime,
                    updatedAt: nowTime,
                  ),
                );

                if (isRecurring) {
                  final recurDao = ref.read(recurringTransactionsDaoProvider);
                  final nextRun = DateTime(nowTime.year, nowTime.month + 1, recurringDayOfMonth);
                  await recurDao.createRule(
                    RecurringRulesCompanion.insert(
                      id: const Uuid().v4(),
                      title: name,
                      transactionType: 'income',
                      sourceAccountId: defaultAccId,
                      categoryId: drift.Value(selectedCategoryId),
                      amountSatang: moneyParsed.satang,
                      currencyCode: 'THB',
                      frequency: 'monthly',
                      dayOfMonth: drift.Value(recurringDayOfMonth),
                      nextRunDate: nextRun,
                      isActive: const drift.Value(true),
                      autoPost: const drift.Value(false),
                      note: drift.Value('[accrued] $effectiveTag'),
                      createdAt: nowTime,
                      updatedAt: nowTime,
                    ),
                  );
                }

                if (mounted) {
                  ref.read(transactionsVersionProvider.notifier).state++;
                }
                if (ctx.mounted) Navigator.pop(ctx);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        isThai
                            ? (isRecurring ? 'บันทึกรายการค้างรับและตั้งรายการประจำแล้ว' : 'บันทึกรายการค้างรับเรียบร้อย')
                            : 'Accrued income added!',
                      ),
                      backgroundColor: VaultTheme.positive(context),
                    ),
                  );
                }
              },
            ),
          );
        },
      ),
      );
    } finally {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        nameController.dispose();
        amountController.dispose();
        tagController.dispose();
      });
    }
  }
}
