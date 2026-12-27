import 'dart:math' as math;
import 'package:drift/drift.dart' as drift;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/vault_theme.dart';
import '../../../../core/widgets/adaptive_form_modal.dart';
import 'liability_form_dialog.dart';
import '../../../core/widgets/app_dropdown.dart';

String _formatSatangForInput(int satang) {
  final sign = satang < 0 ? '-' : '';
  final abs = satang.abs();
  return '$sign${abs ~/ 100}.${(abs % 100).toString().padLeft(2, '0')}';
}

class LiabilitiesInsuranceScreen extends ConsumerStatefulWidget {
  const LiabilitiesInsuranceScreen({super.key});

  @override
  ConsumerState<LiabilitiesInsuranceScreen> createState() =>
      _LiabilitiesInsuranceScreenState();
}

class _LiabilitiesInsuranceScreenState
    extends ConsumerState<LiabilitiesInsuranceScreen> {
  void _reload() {
    if (mounted) setState(() {});
  }

  Color _adaptiveLinkColor(BuildContext context) {
    return VaultTheme.isDark(context)
        ? const Color(0xFF64B5F6)
        : const Color(0xFF1E6BB8);
  }

  @override
  Widget build(BuildContext context) {
    final dao = ref.watch(liabilitiesDaoProvider);
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final theme = Theme.of(context);
    final isDark = VaultTheme.isDark(context);

    return Scaffold(
      backgroundColor: VaultTheme.background(context),
      appBar: AppBar(
        backgroundColor: VaultTheme.surface(context),
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          isThai ? 'ทะเบียนหนี้สิน' : 'Debt Registry',
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: VaultTheme.primaryText(context),
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(
            height: 1,
            thickness: 0.75,
            color: VaultTheme.border(context),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: VaultTheme.accent(context),
        foregroundColor: theme.colorScheme.onPrimary,
        onPressed: () async {
          final created = await LiabilityFormDialog.show(context);
          if (created == true) _reload();
        },
        icon: const Icon(Icons.add),
        label: Text(isThai ? 'เพิ่มหนี้สิน' : 'Add Debt'),
      ),
      body: SafeArea(
        top: false,
        child: FutureBuilder<List<dynamic>>(
          future: Future.wait([
            dao.getActiveLiabilities(),
            dao.getTotalLiabilitiesSatang(),
            dao.getShortTermLiabilitiesSatang(),
            dao.getTotalMonthlyPaymentSatang(),
            ref.read(accountsDaoProvider).getActiveAccounts(),
          ]),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            if (snapshot.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    isThai
                        ? 'เกิดข้อผิดพลาด: ${snapshot.error}'
                        : 'Error: ${snapshot.error}',
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      color: VaultTheme.negative(context),
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              );
            }

            final items = snapshot.data![0] as List<Liability>;
            final totalDebtsSatang = snapshot.data![1] as int;
            final shortTermSatang = snapshot.data![2] as int;
            final monthlyPaymentSatang = snapshot.data![3] as int;
            final accounts = snapshot.data![4] as List<Account>;
            final accountsMap = {for (final a in accounts) a.id: a};

            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 920),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                  children: [
                    // Summary Flat Container
                    Container(
                      decoration: BoxDecoration(
                        color: VaultTheme.surface(context),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: VaultTheme.negative(context).withValues(alpha: 0.35),
                          width: 0.85,
                        ),
                      ),
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      isThai ? 'ยอดหนี้รวมทั้งหมด' : 'Total Debt Balance',
                                      style: TextStyle(
                                        fontFamily: VaultTheme.fontFamily,
                                        fontSize: 12,
                                        color: VaultTheme.secondaryText(context),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    FittedBox(
                                      alignment: Alignment.centerLeft,
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        Money(totalDebtsSatang).format(symbol: '฿'),
                                        style: VaultTheme.tabular(
                                          fontSize: 22,
                                          fontWeight: FontWeight.w700,
                                          color: VaultTheme.negative(context),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      isThai ? 'ภาระผ่อนต่อเดือน' : 'Monthly Payment',
                                      style: TextStyle(
                                        fontFamily: VaultTheme.fontFamily,
                                        fontSize: 12,
                                        color: VaultTheme.secondaryText(context),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    FittedBox(
                                      alignment: Alignment.centerRight,
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        Money(monthlyPaymentSatang).format(symbol: '฿'),
                                        style: VaultTheme.tabular(
                                          fontSize: 18,
                                          fontWeight: FontWeight.w700,
                                          color: VaultTheme.primaryText(context),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Divider(
                              height: 1,
                              thickness: 0.7,
                              color: VaultTheme.border(context),
                            ),
                          ),
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            spacing: 12,
                            runSpacing: 6,
                            children: [
                              Text(
                                '${isThai ? "หนี้ระยะสั้น (<= 1 ปี)" : "Short-term (<= 1 yr)"}: ${Money(shortTermSatang).format(symbol: '฿')}',
                                style: VaultTheme.tabular(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: VaultTheme.secondaryText(context),
                                ),
                              ),
                              Text(
                                '${isThai ? "หนี้ระยะยาว" : "Long-term"}: ${Money(totalDebtsSatang - shortTermSatang).format(symbol: '฿')}',
                                style: VaultTheme.tabular(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: VaultTheme.secondaryText(context),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    if (items.isEmpty)
                      Container(
                        decoration: BoxDecoration(
                          color: VaultTheme.surface(context),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: VaultTheme.border(context),
                            width: 0.8,
                          ),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 40,
                        ),
                        alignment: Alignment.center,
                        child: Column(
                          children: [
                            Icon(
                              Icons.check_circle_outline,
                              size: 56,
                              color: VaultTheme.positive(context),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              isThai ? 'ไม่มีภาระหนี้สินคงค้าง' : 'No Outstanding Debts',
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: VaultTheme.primaryText(context),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              isThai
                                  ? 'คุณไม่มีหนี้สินที่บันทึกไว้ในระบบ'
                                  : 'You have no debts recorded in the system.',
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontSize: 13,
                                color: VaultTheme.secondaryText(context),
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      )
                    else ...[
                      Padding(
                        padding: const EdgeInsets.only(left: 4, bottom: 8),
                        child: Text(
                          isThai
                              ? 'รายการหนี้สินทั้งหมด (${items.length})'
                              : 'All Debt Items (${items.length})',
                          style: TextStyle(
                            fontFamily: VaultTheme.fontFamily,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: VaultTheme.secondaryText(context),
                          ),
                        ),
                      ),
                      Container(
                        decoration: BoxDecoration(
                          color: VaultTheme.surface(context),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: VaultTheme.border(context),
                            width: 0.8,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            for (int i = 0; i < items.length; i++) ...[
                              _buildLiabilityRow(
                                context,
                                item: items[i],
                                linkedAccount: items[i].linkedAccountId != null
                                    ? accountsMap[items[i].linkedAccountId]
                                    : null,
                                accounts: accounts,
                                dao: dao,
                                isThai: isThai,
                                isDark: isDark,
                              ),
                              if (i < items.length - 1)
                                Divider(
                                  height: 1,
                                  thickness: 0.7,
                                  indent: 16,
                                  endIndent: 16,
                                  color: VaultTheme.border(context),
                                ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildLiabilityRow(
    BuildContext context, {
    required Liability item,
    required Account? linkedAccount,
    required List<Account> accounts,
    required dynamic dao,
    required bool isThai,
    required bool isDark,
  }) {
    final negative = VaultTheme.negative(context);
    final accent = VaultTheme.accent(context);
    final linkColor = _adaptiveLinkColor(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: negative.withValues(alpha: isDark ? 0.18 : 0.12),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: negative.withValues(alpha: 0.4)),
                      ),
                      child: Text(
                        _getTypeLabel(item.liabilityType, isThai),
                        style: TextStyle(
                          fontFamily: VaultTheme.fontFamily,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: negative,
                        ),
                      ),
                    ),
                    if (item.isShortTerm)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: VaultTheme.surfaceSubtle(context),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: VaultTheme.border(context)),
                        ),
                        child: Text(
                          isThai ? 'ระยะสั้น' : 'Short-term',
                          style: TextStyle(
                            fontFamily: VaultTheme.fontFamily,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: VaultTheme.secondaryText(context),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                icon: Icon(
                  Icons.edit_outlined,
                  size: 19,
                  color: VaultTheme.secondaryText(context),
                ),
                visualDensity: VisualDensity.compact,
                tooltip: isThai ? 'แก้ไข' : 'Edit',
                onPressed: () async {
                  final edited = await LiabilityFormDialog.show(context, liability: item);
                  if (edited == true) _reload();
                },
              ),
              IconButton(
                icon: Icon(Icons.delete_outline, size: 19, color: negative),
                visualDensity: VisualDensity.compact,
                tooltip: isThai ? 'ลบ' : 'Delete',
                onPressed: () => _confirmDeleteLiability(item, dao, isThai),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            item.name,
            style: TextStyle(
              fontFamily: VaultTheme.fontFamily,
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: VaultTheme.primaryText(context),
            ),
          ),
          if (linkedAccount != null) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(Icons.link, size: 14, color: linkColor),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    isThai
                        ? 'เชื่อมกับบัญชี: ${linkedAccount.name} (ดึงยอดสด)'
                        : 'Linked account: ${linkedAccount.name} (Live balance)',
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: linkColor,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isThai ? 'ยอดหนี้คงเหลือ' : 'Remaining Balance',
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 11,
                        color: VaultTheme.secondaryText(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      alignment: Alignment.centerLeft,
                      fit: BoxFit.scaleDown,
                      child: Text(
                        Money(item.remainingPrincipalSatang).format(symbol: '฿'),
                        style: VaultTheme.tabular(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: VaultTheme.primaryText(context),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isThai ? 'ผ่อนเดือนละ' : 'Monthly Payment',
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 11,
                        color: VaultTheme.secondaryText(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      alignment: Alignment.centerLeft,
                      fit: BoxFit.scaleDown,
                      child: Text(
                        Money(item.monthlyPaymentSatang).format(symbol: '฿'),
                        style: VaultTheme.tabular(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: VaultTheme.primaryText(context),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      isThai ? 'ดอกเบี้ย/ปี' : 'Interest/yr',
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 11,
                        color: VaultTheme.secondaryText(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      alignment: Alignment.centerRight,
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '${item.interestRatePercent}%',
                        style: VaultTheme.tabular(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: VaultTheme.primaryText(context),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (item.note != null && item.note!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              '${isThai ? "หมายเหตุ" : "Note"}: ${item.note!}',
              style: TextStyle(
                fontFamily: VaultTheme.fontFamily,
                fontSize: 12,
                color: VaultTheme.secondaryText(context),
              ),
            ),
          ],
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              icon: Icon(Icons.payment, size: 16, color: accent),
              label: Text(
                isThai ? 'บันทึกชำระค่างวด' : 'Pay Installment',
                style: TextStyle(
                  fontFamily: VaultTheme.fontFamily,
                  fontWeight: FontWeight.w600,
                  color: accent,
                ),
              ),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 10),
                side: BorderSide(color: accent.withValues(alpha: 0.55)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () => _showPaymentDialog(item, accounts, isThai),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDeleteLiability(
    Liability item,
    dynamic dao,
    bool isThai,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: VaultTheme.surface(ctx),
        title: Text(
          isThai ? 'ยืนยันลบหนี้สิน' : 'Confirm Delete Debt',
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            color: VaultTheme.primaryText(ctx),
          ),
        ),
        content: Text(
          isThai
              ? 'คุณต้องการลบ "${item.name}" หรือไม่?'
              : 'Are you sure you want to delete "${item.name}"?',
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            color: VaultTheme.secondaryText(ctx),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(isThai ? 'ยกเลิก' : 'Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: VaultTheme.negative(ctx),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(isThai ? 'ลบ' : 'Delete'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await dao.deleteLiability(item.id);
      _reload();
    }
  }

  Future<void> _showPaymentDialog(
    Liability item,
    List<Account> accounts,
    bool isThai,
  ) async {
    final defaultAccount =
        accounts.where((a) => a.id == item.linkedAccountId).firstOrNull ??
            (accounts.isNotEmpty ? accounts.first : null);
    String? selectedAccountId = defaultAccount?.id;
    final amountController = TextEditingController(
      text: _formatSatangForInput(item.monthlyPaymentSatang),
    );
    final noteController = TextEditingController(
      text: isThai
          ? 'ชำระค่างวด: ${item.name}'
          : 'Installment payment: ${item.name}',
    );
    DateTime paymentDate = DateTime.now();
    bool deductPrincipal = true;
    String? errorMsg;

    bool? confirmed;
    try {
      confirmed = await showAdaptiveFormModal<bool>(
      context: context,
      builder: (ctx, isBottomSheet) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AdaptiveFormModalShell(
            isBottomSheet: isBottomSheet,
            title: isThai ? 'บันทึกชำระค่างวด' : 'Record Installment Payment',
            subtitle:
                '${item.name} · ${isThai ? "คงเหลือ" : "Remaining"} ${Money(item.remainingPrincipalSatang).format(symbol: "฿")}',
            leadingIcon: Icons.payments_outlined,
            body: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (errorMsg != null) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: VaultTheme.negative(ctx).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: VaultTheme.negative(ctx).withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      errorMsg!,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 12.5,
                        color: VaultTheme.negative(ctx),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
                AppDropdownFormField<String>(
                  initialValue: selectedAccountId,
                  isExpanded: true,
                  dropdownColor: VaultTheme.surface(ctx),
                  decoration: AdaptiveFormModalShell.inputDecoration(
                    ctx,
                    labelText: isThai ? 'ตัดจ่ายจากบัญชี' : 'Pay from Account',
                  ),
                  items: accounts
                      .map((a) => DropdownMenuItem(
                            value: a.id,
                            child: Text(
                              '${a.name} (${a.currencyCode})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ))
                      .toList(),
                  onChanged: (val) => setDialogState(() => selectedAccountId = val),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amountController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                  ],
                  style: VaultTheme.tabular(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: VaultTheme.primaryText(ctx),
                  ),
                  decoration: AdaptiveFormModalShell.inputDecoration(
                    ctx,
                    labelText: isThai ? 'จำนวนเงินที่ชำระ (บาท)' : 'Payment Amount (THB)',
                    prefixText: '฿ ',
                  ),
                ),
                const SizedBox(height: 12),
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: paymentDate,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2030),
                    );
                    if (picked != null) {
                      setDialogState(() => paymentDate = picked);
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                    decoration: BoxDecoration(
                      color: VaultTheme.surfaceSubtle(ctx).withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: VaultTheme.border(ctx).withValues(alpha: 0.75),
                        width: 0.8,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.calendar_today,
                          size: 18,
                          color: VaultTheme.secondaryText(ctx),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isThai ? 'วันที่ชำระ' : 'Payment Date',
                                style: TextStyle(
                                  fontFamily: VaultTheme.fontFamily,
                                  fontSize: 11.5,
                                  color: VaultTheme.secondaryText(ctx),
                                ),
                              ),
                              Text(
                                DateFormat('dd/MM/yyyy').format(paymentDate),
                                style: VaultTheme.tabular(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: VaultTheme.primaryText(ctx),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  value: deductPrincipal,
                  activeTrackColor: VaultTheme.accent(ctx).withValues(alpha: 0.45),
                  activeThumbColor: VaultTheme.accent(ctx),
                  title: Text(
                    isThai ? 'หักลดยอดหนี้คงเหลืออัตโนมัติ' : 'Auto-deduct from remaining debt',
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: VaultTheme.primaryText(ctx),
                    ),
                  ),
                  onChanged: (val) => setDialogState(() => deductPrincipal = val),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: noteController,
                  decoration: AdaptiveFormModalShell.inputDecoration(
                    ctx,
                    labelText: isThai ? 'บันทึกช่วยจำ' : 'Note',
                  ),
                ),
              ],
            ),
            footer: AdaptiveFormFooter(
              cancelLabel: isThai ? 'ยกเลิก' : 'Cancel',
              submitLabel: isThai ? 'ยืนยันการชำระ' : 'Confirm',
              onCancel: () => Navigator.of(ctx).pop(false),
              onSubmit: () {
                final parsed = Money.tryParse(amountController.text);
                if (parsed == null || parsed.inSatang <= 0) {
                  setDialogState(() {
                    errorMsg = isThai
                        ? 'กรุณาระบุจำนวนเงินที่มากกว่า 0'
                        : 'Please enter an amount greater than 0';
                  });
                  return;
                }
                if (selectedAccountId == null) {
                  setDialogState(() {
                    errorMsg = isThai ? 'กรุณาเลือกบัญชี' : 'Please select an account';
                  });
                  return;
                }
                Navigator.of(ctx).pop(true);
              },
            ),
          );
        },
      ),
    );

    if (confirmed == true && selectedAccountId != null) {
      final parsedMoney = Money.tryParse(amountController.text);
      if (parsedMoney == null || parsedMoney.inSatang <= 0) return;
      final satang = parsedMoney.inSatang;
      final now = DateTime.now();

      final txDao = ref.read(transactionsDaoProvider);
      await txDao.insertTransaction(
        TransactionsCompanion.insert(
          id: const Uuid().v4(),
          transactionType: 'expense',
          sourceAccountId: drift.Value(selectedAccountId),
          amountOriginalSatang: satang,
          currencyCode: 'THB',
          amountThbSatang: satang,
          note: drift.Value(noteController.text.trim()),
          tag: drift.Value('debt_payment:${item.id}'),
          transactionDate: paymentDate,
          createdAt: now,
          updatedAt: now,
        ),
      );

      if (deductPrincipal) {
        final newPrincipal = math.max(0, item.remainingPrincipalSatang - satang);
        await ref.read(liabilitiesDaoProvider).updateLiability(
              LiabilitiesCompanion(
                id: drift.Value(item.id),
                remainingPrincipalSatang: drift.Value(newPrincipal),
                updatedAt: drift.Value(now),
              ),
            );
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isThai
                  ? 'บันทึกการชำระค่างวดเรียบร้อยแล้ว (${Money(satang).format(symbol: "฿")})'
                  : 'Payment of ${Money(satang).format(symbol: "฿")} recorded successfully',
            ),
          ),
        );
        _reload();
      }
    }
    } finally {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        amountController.dispose();
        noteController.dispose();
      });
    }
  }

  String _getTypeLabel(String type, bool isThai) {
    switch (type) {
      case 'credit_card':
        return isThai ? 'บัตรเครดิต' : 'Credit Card';
      case 'personal_loan':
        return isThai ? 'สินเชื่อบุคคล' : 'Personal Loan';
      case 'mortgage':
        return isThai ? 'สินเชื่อบ้าน' : 'Mortgage';
      case 'car_loan':
      case 'auto_loan':
        return isThai ? 'สินเชื่อรถยนต์' : 'Auto Loan';
      case 'student_loan':
        return isThai ? 'กยศ.' : 'Student Loan';
      default:
        return isThai ? 'หนี้สินอื่นๆ' : 'Other Debt';
    }
  }
}
