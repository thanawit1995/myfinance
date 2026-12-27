import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/daos/credit_card_dao.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/vault_theme.dart';
import '../../../../core/widgets/adaptive_form_modal.dart';
import 'edit_credit_card_dialog.dart';
import '../../../core/widgets/app_dropdown.dart';

class CreditCardSummaryScreen extends ConsumerStatefulWidget {
  final Account account;

  const CreditCardSummaryScreen({super.key, required this.account});

  @override
  ConsumerState<CreditCardSummaryScreen> createState() => _CreditCardSummaryScreenState();
}

class _CreditCardSummaryScreenState extends ConsumerState<CreditCardSummaryScreen> {
  int _selectedCycleIndex = 0; // 0..5 = statementCycles, 6 = All transactions
  late Account _currentAccount;

  @override
  void initState() {
    super.initState();
    _currentAccount = widget.account;
  }

  Future<void> _openEditDialog() async {
    final changed = await EditCreditCardDialog.show(context, account: _currentAccount);
    if (changed == true && mounted) {
      final updated = await ref.read(accountsDaoProvider).getAccountById(_currentAccount.id);
      if (updated != null && mounted) {
        setState(() {
          _currentAccount = updated;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(transactionsVersionProvider);
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final ccDao = ref.watch(creditCardDaoProvider);
    final dateFormat = DateFormat('d MMM yyyy');

    final bg = VaultTheme.background(context);
    final surface = VaultTheme.surface(context);
    final surfaceSubtle = VaultTheme.surfaceSubtle(context);
    final border = VaultTheme.border(context);
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final accent = VaultTheme.accent(context);
    final negative = VaultTheme.negative(context);
    final positive = VaultTheme.positive(context);
    final isDark = VaultTheme.isDark(context);
    final hairlineColor = border.withValues(alpha: isDark ? 0.45 : 0.7);
    final onAccent = isDark ? const Color(0xFF161311) : Colors.white;

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: surface,
        foregroundColor: primaryText,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          _currentAccount.name,
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 16.5,
            fontWeight: FontWeight.bold,
            color: primaryText,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: isThai ? 'แก้ไขข้อมูลบัตร / รอบบิล' : 'Edit Card & Cycle',
            onPressed: _openEditDialog,
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: isThai ? 'รีเฟรชยอด' : 'Refresh',
            onPressed: () => setState(() {}),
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
            child: FutureBuilder<CreditCardSummary?>(
              future: ccDao.getSummary(_currentAccount.id),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return Center(child: CircularProgressIndicator(color: accent));
                }

                final summary = snapshot.data;
                if (summary == null) {
                  return Center(
                    child: Text(
                      isThai ? 'ไม่พบข้อมูลบัตรเครดิต' : 'Credit card not found',
                      style: TextStyle(color: secondaryText),
                    ),
                  );
                }

                final cycle = summary.cycle;
                final prevStatementMoney = Money(summary.previousStatementDebtSatang);
                final currentCycleMoney = Money(summary.currentCycleDebtSatang);
                final totalDebtMoney = Money(summary.totalDebtSatang);

                final cycles = summary.statementCycles;
                final isViewingAll = _selectedCycleIndex >= cycles.length;
                final selectedCycle = !isViewingAll && _selectedCycleIndex < cycles.length
                    ? cycles[_selectedCycleIndex]
                    : null;
                final displayedTxs = isViewingAll
                    ? summary.allTransactions
                    : (selectedCycle?.transactions ?? summary.currentCycleTransactions);

                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    // 1. Cycle & Cutoff Banner
                    Container(
                      decoration: BoxDecoration(
                        color: surfaceSubtle.withValues(alpha: isDark ? 0.55 : 0.45),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: border.withValues(alpha: isDark ? 0.45 : 0.65), width: 0.7),
                      ),
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.credit_card, size: 20, color: accent),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  isThai ? 'รอบบิลปัจจุบัน' : 'Current Billing Cycle',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: VaultTheme.fontFamily,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                    color: primaryText,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              IconButton(
                                icon: Icon(Icons.edit_calendar_outlined, size: 18, color: accent),
                                tooltip: isThai ? 'แก้ไขวันตัดรอบและวันครบกำหนด' : 'Edit cycle dates',
                                visualDensity: VisualDensity.compact,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                onPressed: _openEditDialog,
                              ),
                              const Spacer(),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: cycle.daysRemaining == 0
                                      ? negative.withValues(alpha: 0.15)
                                      : accent.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: cycle.daysRemaining == 0 ? negative : accent,
                                    width: 0.75,
                                  ),
                                ),
                                child: Text(
                                  cycle.daysRemaining == 0
                                      ? (isThai ? 'ตัดรอบวันนี้!' : 'Closes today!')
                                      : (isThai
                                          ? 'เหลืออีก ${cycle.daysRemaining} วัน'
                                          : '${cycle.daysRemaining} days left'),
                                  style: TextStyle(
                                    fontFamily: VaultTheme.fontFamily,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold,
                                    color: cycle.daysRemaining == 0 ? negative : accent,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${dateFormat.format(cycle.cycleStart)} - ${dateFormat.format(cycle.cycleEnd)}',
                            style: TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: secondaryText,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            isThai
                                ? 'วันครบกำหนดชำระ: วันที่ ${cycle.dueDay} ของเดือนถัดไป'
                                : 'Payment due: day ${cycle.dueDay} of next month',
                            style: TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              fontSize: 12,
                              color: secondaryText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // 2. Breakdown Cards: Previous Statement vs Current Cycle
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: surface,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: summary.previousStatementDebtSatang > 0
                                    ? negative.withValues(alpha: 0.5)
                                    : border,
                                width: 0.75,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isThai ? 'ยอดรอบที่แล้ว\n(ต้องชำระรอบนี้)' : 'Previous Statement\n(Due this cycle)',
                                  style: TextStyle(
                                    fontFamily: VaultTheme.fontFamily,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: summary.previousStatementDebtSatang > 0 ? negative : secondaryText,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                FittedBox(
                                  alignment: Alignment.centerLeft,
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    prevStatementMoney.format(symbol: '฿'),
                                    style: VaultTheme.tabular(
                                      fontSize: 17,
                                      fontWeight: FontWeight.bold,
                                      color: summary.previousStatementDebtSatang > 0 ? negative : primaryText,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: surface,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: border, width: 0.75),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isThai ? 'ยอดรอบปัจจุบัน\n(กำลังสะสม)' : 'Current Cycle\n(Unbilled)',
                                  style: TextStyle(
                                    fontFamily: VaultTheme.fontFamily,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: secondaryText,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                FittedBox(
                                  alignment: Alignment.centerLeft,
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    currentCycleMoney.format(symbol: '฿'),
                                    style: VaultTheme.tabular(
                                      fontSize: 17,
                                      fontWeight: FontWeight.bold,
                                      color: primaryText,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // 3. Total Debt Row + Pay Button
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: surface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: border, width: 0.75),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isThai ? 'หนี้ค้างชำระรวมทั้งหมด' : 'Total Outstanding Balance',
                                  style: TextStyle(
                                    fontFamily: VaultTheme.fontFamily,
                                    fontSize: 12.5,
                                    color: secondaryText,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                FittedBox(
                                  alignment: Alignment.centerLeft,
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    totalDebtMoney.format(symbol: '฿'),
                                    style: VaultTheme.tabular(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 20,
                                      color: summary.totalDebtSatang > 0 ? negative : positive,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: positive,
                              foregroundColor: onAccent,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            icon: const Icon(Icons.payments_outlined, size: 18),
                            label: Text(
                              isThai ? 'ชำระหนี้' : 'Pay Card',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                            ),
                            onPressed: () => _showPaymentSheet(summary, isThai),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // 4. Billing Cycle Selector Pills
                    Text(
                      isThai ? 'เลือกรอบบิลที่ต้องการดู' : 'Select Statement Cycle',
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: primaryText,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          ...List.generate(cycles.length, (idx) {
                            final c = cycles[idx];
                            final isSelected = _selectedCycleIndex == idx;
                            return Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(18),
                                onTap: () => setState(() => _selectedCycleIndex = idx),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                                  decoration: BoxDecoration(
                                    color: isSelected ? accent : surface,
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(
                                      color: isSelected ? accent : border,
                                      width: 0.75,
                                    ),
                                  ),
                                  child: Text(
                                    c.label,
                                    style: TextStyle(
                                      fontFamily: VaultTheme.fontFamily,
                                      fontSize: 12,
                                      fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                      color: isSelected ? onAccent : primaryText,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }),
                          InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: () => setState(() => _selectedCycleIndex = cycles.length),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                              decoration: BoxDecoration(
                                color: isViewingAll ? accent : surface,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: isViewingAll ? accent : border,
                                  width: 0.75,
                                ),
                              ),
                              child: Text(
                                isThai ? 'ทั้งหมด (${summary.allTransactions.length})' : 'All (${summary.allTransactions.length})',
                                style: TextStyle(
                                  fontFamily: VaultTheme.fontFamily,
                                  fontSize: 12,
                                  fontWeight: isViewingAll ? FontWeight.bold : FontWeight.normal,
                                  color: isViewingAll ? onAccent : primaryText,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // 5. Selected Cycle Summary Details
                    if (!isViewingAll && selectedCycle != null) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: surfaceSubtle.withValues(alpha: isDark ? 0.5 : 0.45),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: border.withValues(alpha: 0.7), width: 0.7),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                '${dateFormat.format(selectedCycle.cycleStart)} - ${dateFormat.format(selectedCycle.cycleEnd)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12, color: secondaryText),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '${isThai ? "ยอดใช้จ่าย" : "Charges"}: ${Money(selectedCycle.chargesSatang).format(symbol: '฿')}',
                              style: VaultTheme.tabular(
                                fontSize: 12.5,
                                fontWeight: FontWeight.bold,
                                color: primaryText,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    // 6. Transactions List Header
                    Text(
                      isThai
                          ? 'รายการใช้จ่าย (${displayedTxs.length} รายการ)'
                          : 'Transactions (${displayedTxs.length})',
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: primaryText,
                      ),
                    ),
                    const SizedBox(height: 6),

                    if (displayedTxs.isEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 36),
                        alignment: Alignment.center,
                        child: Column(
                          children: [
                            Icon(Icons.receipt_long_outlined, size: 36, color: secondaryText),
                            const SizedBox(height: 8),
                            Text(
                              isThai ? 'ไม่มีรายการในรอบนี้' : 'No transactions in this cycle',
                              style: TextStyle(fontSize: 13, color: secondaryText),
                            ),
                          ],
                        ),
                      )
                    else
                      ...List.generate(displayedTxs.length, (idx) {
                        final tx = displayedTxs[idx];
                        final isExpense = tx.transactionType == 'expense';
                        final cost = tx.amountThbSatang + tx.feeThbSatang;
                        final money = Money(cost);

                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 9),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 18,
                                    backgroundColor: (isExpense ? negative : positive).withValues(alpha: 0.12),
                                    child: Icon(
                                      isExpense ? Icons.shopping_bag_outlined : Icons.check_circle_outline,
                                      color: isExpense ? negative : positive,
                                      size: 18,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          tx.note?.isNotEmpty == true
                                              ? tx.note!
                                              : (isExpense
                                                  ? (isThai ? 'รูดบัตรเครดิต' : 'Credit Card Charge')
                                                  : (isThai ? 'ชำระหนี้บัตรเครดิต' : 'Payment')),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: VaultTheme.fontFamily,
                                            fontWeight: FontWeight.w600,
                                            fontSize: 13.5,
                                            color: primaryText,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          DateFormat('d MMM yyyy, HH:mm').format(tx.transactionDate),
                                          style: TextStyle(fontSize: 11.5, color: secondaryText),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    isExpense
                                        ? '-${money.format(symbol: '฿')}'
                                        : '+${money.format(symbol: '฿')}',
                                    style: VaultTheme.tabular(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                      color: isExpense ? negative : positive,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (idx < displayedTxs.length - 1)
                              Divider(height: 1, thickness: 0.6, color: hairlineColor),
                          ],
                        );
                      }),
                    const SizedBox(height: 30),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showPaymentSheet(CreditCardSummary summary, bool isThai) async {
    final accDao = ref.read(accountsDaoProvider);
    final allAccounts = await accDao.getActiveAccounts();
    final bankAccounts = allAccounts.where((a) => a.accountType != 'credit_card').toList();

    if (bankAccounts.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isThai
              ? 'ไม่พบบัญชีเงินฝากสำหรับชำระหนี้ กรุณาเพิ่มบัญชีเงินฝากก่อน'
              : 'No bank account found to make payment'),
        ),
      );
      return;
    }

    String selectedBankId = bankAccounts.first.id;
    final defaultSatang = summary.previousStatementDebtSatang > 0
        ? summary.previousStatementDebtSatang
        : summary.totalDebtSatang;
    final amountController = TextEditingController(
      text: defaultSatang > 0 ? Money(defaultSatang).toDecimal.toStringAsFixed(2) : '',
    );
    DateTime paymentDate = DateTime.now();

    if (!mounted) {
      amountController.dispose();
      return;
    }

    bool? confirmed;
    try {
      confirmed = await showAdaptiveFormModal<bool>(
      context: context,
      builder: (sheetCtx, isBottomSheet) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final isDark = VaultTheme.isDark(ctx);
            final primaryText = VaultTheme.primaryText(ctx);
            final secondaryText = VaultTheme.secondaryText(ctx);
            final border = VaultTheme.border(ctx);
            final surface = VaultTheme.surface(ctx);
            final surfaceSubtle = VaultTheme.surfaceSubtle(ctx);
            final accent = VaultTheme.accent(ctx);

            return AdaptiveFormModalShell(
              isBottomSheet: isBottomSheet,
              title: isThai ? 'บันทึกชำระหนี้บัตรเครดิต' : 'Record Credit Card Payment',
              leadingIcon: Icons.payments_outlined,
              maxDialogWidth: 480,
              body: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppDropdownFormField<String>(
                    isExpanded: true,
                    dropdownColor: surface,
                    style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 14),
                    decoration: AdaptiveFormModalShell.inputDecoration(
                      ctx,
                      labelText: isThai ? 'หักเงินจากบัญชี' : 'Pay from Account',
                    ),
                    initialValue: selectedBankId,
                    items: bankAccounts.map((a) {
                      return DropdownMenuItem(
                        value: a.id,
                        child: Text(
                          '${a.name} (${a.currencyCode})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) setSheetState(() => selectedBankId = val);
                    },
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: amountController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                    ],
                    style: VaultTheme.tabular(fontSize: 15, fontWeight: FontWeight.w700, color: primaryText),
                    decoration: AdaptiveFormModalShell.inputDecoration(
                      ctx,
                      labelText: isThai ? 'จำนวนเงินที่ชำระ (บาท)' : 'Payment Amount (THB)',
                      prefixText: '฿ ',
                    ),
                  ),
                  const SizedBox(height: 14),
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: paymentDate,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2050),
                      );
                      if (picked != null) {
                        setSheetState(() => paymentDate = picked);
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
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.calendar_today, size: 17, color: accent),
                              const SizedBox(width: 8),
                              Text(
                                '${isThai ? "วันที่ชำระ" : "Payment Date"}: ${DateFormat("d MMM yyyy").format(paymentDate)}',
                                style: TextStyle(
                                  fontFamily: VaultTheme.fontFamily,
                                  fontSize: 13.5,
                                  color: primaryText,
                                ),
                              ),
                            ],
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
                submitLabel: isThai ? 'ยืนยันบันทึกชำระหนี้' : 'Confirm Payment',
                onCancel: () => Navigator.of(ctx).pop(false),
                onSubmit: () {
                  final money = Money.tryParse(amountController.text.trim().replaceAll(',', ''));
                  if (money == null || money.satang <= 0) return;
                  Navigator.of(ctx).pop(true);
                },
              ),
            );
          },
        );
      },
      );

      if (confirmed == true) {
        final money = Money.tryParse(amountController.text.trim().replaceAll(',', ''));
        if (money == null || money.satang <= 0) return;

        await ref.read(creditCardDaoProvider).recordCreditCardPayment(
          fromAccountId: selectedBankId,
          creditCardAccountId: widget.account.id,
          amountSatang: money.satang,
          paymentDate: paymentDate,
        );

        ref.read(transactionsVersionProvider.notifier).state++;

        if (mounted) {
          setState(() {});
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              duration: const Duration(seconds: 5),
              backgroundColor: VaultTheme.positive(context),
              content: Text(
                isThai
                    ? 'บันทึกการชำระหนี้บัตร ${widget.account.name} จำนวน ${money.format(symbol: '฿')} เรียบร้อยแล้ว'
                    : 'Successfully recorded payment of ${money.format(symbol: '฿')}',
              ),
            ),
          );
        }
      }
    } finally {
      WidgetsBinding.instance.addPostFrameCallback((_) => amountController.dispose());
    }
  }
}
