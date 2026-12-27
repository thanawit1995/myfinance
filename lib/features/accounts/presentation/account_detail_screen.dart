import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/vault_theme.dart';
import '../../../../core/widgets/adaptive_form_modal.dart';
import '../../../../core/widgets/app_icon_selector.dart';
import '../../../../core/widgets/category_icon_helper.dart';
import '../../transactions/presentation/edit_transaction_dialog.dart';
import '../../investments/domain/investment_tx_helper.dart';
import '../../investments/presentation/investment_linked_tx_dialog.dart';

class AccountDetailScreen extends ConsumerStatefulWidget {
  final Account account;

  const AccountDetailScreen({super.key, required this.account});

  @override
  ConsumerState<AccountDetailScreen> createState() => _AccountDetailScreenState();
}

class _AccountDetailScreenState extends ConsumerState<AccountDetailScreen> {
  late String _accountName;
  late String? _accountIcon;
  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);
  DateTimeRange? _customDateRange;
  bool _isCustomRange = false;

  @override
  void initState() {
    super.initState();
    _accountName = widget.account.name;
    _accountIcon = widget.account.icon;
  }

  DateTime get _startDate {
    if (_isCustomRange && _customDateRange != null) {
      return DateTime(_customDateRange!.start.year, _customDateRange!.start.month, _customDateRange!.start.day);
    }
    return DateTime(_selectedMonth.year, _selectedMonth.month, 1);
  }

  DateTime get _endDate {
    if (_isCustomRange && _customDateRange != null) {
      return DateTime(_customDateRange!.end.year, _customDateRange!.end.month, _customDateRange!.end.day, 23, 59, 59);
    }
    return DateTime(
      _selectedMonth.month == 12 ? _selectedMonth.year + 1 : _selectedMonth.year,
      _selectedMonth.month == 12 ? 1 : _selectedMonth.month + 1,
      0,
      23,
      59,
      59,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = VaultTheme.isDark(context);
    final bg = VaultTheme.background(context);
    final surface = VaultTheme.surface(context);
    final surfaceSubtle = VaultTheme.surfaceSubtle(context);
    final border = VaultTheme.border(context);
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final mutedText = VaultTheme.mutedText(context);
    final positive = VaultTheme.positive(context);
    final negative = VaultTheme.negative(context);
    final accent = VaultTheme.accent(context);
    final hairlineColor = border.withValues(alpha: isDark ? 0.45 : 0.7);

    final accDao = ref.watch(accountsDaoProvider);
    final txDao = ref.watch(transactionsDaoProvider);
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final isUsd = widget.account.currencyCode == 'USD';
    final iconAccent = isUsd ? positive : accent;

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: surface,
        foregroundColor: primaryText,
        title: Row(
          children: [
            Builder(
              builder: (context) {
                final iconStr = _accountIcon ?? 'account_balance';
                final isCustomImage = iconStr.startsWith('data:image');
                if (isCustomImage) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: SizedBox(
                      width: 32,
                      height: 32,
                      child: CategoryIconHelper.buildIconWidget(iconStr, size: 32),
                    ),
                  );
                }
                return Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: CircleAvatar(
                    radius: 16,
                    backgroundColor: iconAccent.withValues(alpha: isDark ? 0.20 : 0.12),
                    child: CategoryIconHelper.buildIconWidget(
                      iconStr,
                      size: 18,
                      color: iconAccent,
                    ),
                  ),
                );
              },
            ),
            Expanded(
              child: Text(
                _accountName,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: VaultTheme.fontFamily,
                  fontSize: 16.5,
                  fontWeight: FontWeight.w700,
                  color: primaryText,
                ),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: isThai ? 'แก้ไขบัญชี (ชื่อและไอคอน)' : 'Edit account (Name & Icon)',
            onPressed: () => _editAccount(isThai),
          ),
          IconButton(
            icon: Icon(widget.account.isActive ? Icons.archive_outlined : Icons.unarchive_outlined),
            tooltip: widget.account.isActive
                ? (isThai ? 'ปิดการใช้งานบัญชี' : 'Deactivate account')
                : (isThai ? 'เปิดการใช้งานบัญชี' : 'Activate account'),
            onPressed: () => _toggleActive(isThai),
          ),
          IconButton(
            icon: Icon(Icons.delete_outline, color: negative),
            tooltip: isThai ? 'ลบบัญชีนี้ (ย้ายไปถังขยะ)' : 'Delete account (Move to Trash)',
            onPressed: () => _confirmDeleteAccount(isThai),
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
            child: Column(
              children: [
                // Balance Header Block (Minimal Flat)
                FutureBuilder<({int nativeBalanceSatang, int thbEquivalentSatang, Decimal fxRate})>(
                  future: accDao.getAccountBalanceBreakdown(widget.account.id),
                  builder: (context, snapshot) {
                    final data = snapshot.data;
                    final balance = data?.nativeBalanceSatang ?? 0;
                    final thbEquivalent = data?.thbEquivalentSatang ?? 0;
                    final fxRate = data?.fxRate;
                    final symbol = isUsd ? r'$' : '฿';
                    final money = Money(balance);

                    return Container(
                      width: double.infinity,
                      margin: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: surfaceSubtle.withValues(alpha: isDark ? 0.55 : 0.45),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: border.withValues(alpha: isDark ? 0.45 : 0.65), width: 0.7),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isThai ? 'ยอดคงเหลือปัจจุบัน' : 'Current Balance',
                                  style: TextStyle(
                                    fontFamily: VaultTheme.fontFamily,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: secondaryText,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                FittedBox(
                                  alignment: Alignment.centerLeft,
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    money.format(symbol: symbol),
                                    style: VaultTheme.tabular(
                                      fontSize: 28,
                                      fontWeight: FontWeight.w800,
                                      color: primaryText,
                                    ),
                                  ),
                                ),
                                if (isUsd && fxRate != null) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    '≈ ${Money(thbEquivalent).format(symbol: '฿')} (${isThai ? "อัตราแลกเปลี่ยน" : "FX Rate"} ${fxRate.toStringAsFixed(2)} ฿/\$)',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: VaultTheme.tabular(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.bold,
                                      color: accent,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 4),
                                Text(
                                  '${isThai ? "สกุลเงิน" : "Currency"}: ${widget.account.currencyCode} · ${widget.account.isDomestic ? (isThai ? 'ในประเทศ' : 'Domestic') : (isThai ? 'ต่างประเทศ' : 'Offshore')}',
                                  style: TextStyle(
                                    fontFamily: VaultTheme.fontFamily,
                                    fontSize: 11.5,
                                    color: secondaryText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Builder(
                            builder: (context) {
                              final iconStr = _accountIcon ?? 'account_balance';
                              final isCustomImage = iconStr.startsWith('data:image');
                              if (isCustomImage) {
                                return SizedBox(
                                  width: 48,
                                  height: 48,
                                  child: CategoryIconHelper.buildIconWidget(iconStr, size: 48),
                                );
                              }
                              return CircleAvatar(
                                radius: 24,
                                backgroundColor: accent.withValues(alpha: isDark ? 0.20 : 0.12),
                                child: CategoryIconHelper.buildIconWidget(
                                  iconStr,
                                  size: 25,
                                  color: accent,
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    );
                  },
                ),

                // Period Selector Bar
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: border.withValues(alpha: 0.7), width: 0.7),
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          icon: Icon(Icons.chevron_left_rounded, size: 22, color: primaryText),
                          tooltip: isThai ? 'เดือนก่อนหน้า' : 'Previous month',
                          visualDensity: VisualDensity.compact,
                          onPressed: () {
                            setState(() {
                              _isCustomRange = false;
                              _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month - 1);
                            });
                          },
                        ),
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () async {
                              final picked = await showDateRangePicker(
                                context: context,
                                firstDate: DateTime(2020),
                                lastDate: DateTime(2035),
                                initialDateRange: _customDateRange ?? DateTimeRange(start: _startDate, end: _endDate),
                              );
                              if (picked != null) {
                                setState(() {
                                  _isCustomRange = true;
                                  _customDateRange = picked;
                                });
                              }
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    _isCustomRange ? Icons.date_range_rounded : Icons.calendar_month_rounded,
                                    size: 15,
                                    color: accent,
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      _isCustomRange
                                          ? '${DateFormat('d/M/y').format(_customDateRange!.start)} - ${DateFormat('d/M/y').format(_customDateRange!.end)}'
                                          : DateFormat('MMMM yyyy', isThai ? 'th' : 'en_US').format(_selectedMonth),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: VaultTheme.fontFamily,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13.5,
                                        color: primaryText,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          icon: Icon(Icons.chevron_right_rounded, size: 22, color: primaryText),
                          tooltip: isThai ? 'เดือนถัดไป' : 'Next month',
                          visualDensity: VisualDensity.compact,
                          onPressed: () {
                            setState(() {
                              _isCustomRange = false;
                              _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month + 1);
                            });
                          },
                        ),
                        if (_isCustomRange || _selectedMonth.year != DateTime.now().year || _selectedMonth.month != DateTime.now().month)
                          IconButton(
                            icon: Icon(Icons.today_rounded, size: 19, color: accent),
                            tooltip: isThai ? 'กลับมาเดือนปัจจุบัน' : 'Back to current month',
                            visualDensity: VisualDensity.compact,
                            onPressed: () {
                              setState(() {
                                _isCustomRange = false;
                                _customDateRange = null;
                                _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);
                              });
                            },
                          ),
                      ],
                    ),
                  ),
                ),

                // Transaction History List filtered by period
                Expanded(
                  child: FutureBuilder<List<Transaction>>(
                    future: txDao.searchTransactions(
                      accountId: widget.account.id,
                      startDate: _startDate,
                      endDate: _endDate,
                    ),
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return Center(child: CircularProgressIndicator(color: accent));
                      }

                      final transactions = snapshot.data ?? [];

                      int totalInflow = 0;
                      int totalOutflow = 0;
                      for (final t in transactions) {
                        final isExpense = t.sourceAccountId == widget.account.id && t.transactionType != 'income';
                        if (isExpense) {
                          totalOutflow += t.amountThbSatang;
                        } else if (t.isCleared) {
                          totalInflow += t.amountThbSatang;
                        }
                      }

                      return Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    '${isThai ? "รายการทั้งหมด" : "Total"}: ${transactions.length} ${isThai ? "รายการ" : "items"}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: VaultTheme.fontFamily,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: secondaryText,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      '+${Money(totalInflow).format(symbol: '฿')}',
                                      style: VaultTheme.tabular(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: positive,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      '-${Money(totalOutflow).format(symbol: '฿')}',
                                      style: VaultTheme.tabular(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: negative,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          Divider(height: 1, thickness: 0.6, color: hairlineColor),

                          Expanded(
                            child: transactions.isEmpty
                                ? Center(
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(Icons.calendar_today_outlined, size: 40, color: mutedText),
                                        const SizedBox(height: 8),
                                        Text(
                                          isThai ? 'ไม่มีรายการในเดือนนี้ / ช่วงเวลาที่เลือก' : 'No transactions in this period',
                                          style: TextStyle(
                                            fontFamily: VaultTheme.fontFamily,
                                            color: secondaryText,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ],
                                    ),
                                  )
                                : ListView.separated(
                                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                                    itemCount: transactions.length,
                                    separatorBuilder: (_, _) => Divider(height: 1, thickness: 0.6, color: hairlineColor),
                                    itemBuilder: (context, index) {
                                      final tx = transactions[index];
                                      final isExpense = tx.sourceAccountId == widget.account.id && tx.transactionType != 'income';
                                      final money = Money(tx.amountThbSatang);
                                      final color = isExpense ? negative : positive;

                                      final fallbackTitle = isExpense
                                          ? (isThai ? 'รายจ่าย/โอนออก' : 'Expense / Outflow')
                                          : (isThai ? 'รายรับ/โอนเข้า' : 'Income / Inflow');

                                      return InkWell(
                                        borderRadius: BorderRadius.circular(10),
                                        onTap: () async {
                                          if (InvestmentTxHelper.isInvestmentLinked(tx)) {
                                            await showInvestmentLinkedTxDialog(
                                              context,
                                              tx,
                                              onReturnedFromPortfolio: () {
                                                if (mounted) setState(() {});
                                              },
                                            );
                                            return;
                                          }
                                          final changed = await EditTransactionDialog.show(context, tx);
                                          if (changed == true && mounted) {
                                            setState(() {});
                                          }
                                        },
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 9),
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      tx.note?.isNotEmpty == true ? tx.note! : fallbackTitle,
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
                                                      DateFormat('d MMM yyyy, HH:mm').format(tx.transactionDate.toLocal()),
                                                      style: TextStyle(
                                                        fontFamily: VaultTheme.fontFamily,
                                                        fontSize: 11.5,
                                                        color: secondaryText,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Text(
                                                isExpense ? '-${money.format(symbol: '฿')}' : '+${money.format(symbol: '฿')}',
                                                style: VaultTheme.tabular(
                                                  fontWeight: FontWeight.bold,
                                                  color: color,
                                                  fontSize: 14,
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Icon(Icons.edit_outlined, size: 15, color: mutedText),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                          ),
                        ],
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

  Future<void> _toggleActive(bool isThai) async {
    final accDao = ref.read(accountsDaoProvider);
    if (widget.account.isActive) {
      await accDao.deactivateAccount(widget.account.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isThai
                ? 'ปิดการใช้งานบัญชีแล้ว (ยอดเงินจะไม่นับรวมในทรัพย์สินรวม)'
                : 'Account deactivated (excluded from total assets)'),
          ),
        );
        Navigator.of(context).pop();
      }
    } else {
      await accDao.activateAccount(widget.account.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(isThai ? 'เปิดการใช้งานบัญชีเรียบร้อยแล้ว' : 'Account activated successfully')),
        );
        Navigator.of(context).pop();
      }
    }
  }

  Future<void> _confirmDeleteAccount(bool isThai) async {
    final negative = VaultTheme.negative(context);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isThai ? 'ลบบัญชี' : 'Delete Account'),
        content: Text(
          isThai
              ? 'คุณต้องการลบบัญชี "${widget.account.name}" ใช่หรือไม่?\n\nบัญชีและรายการธุรกรรมทั้งหมดจะถูกย้ายไปที่ "ถังขยะ" ในหน้าตั้งค่า และสามารถกู้คืนได้ภายใน 30 วัน'
              : 'Delete account "${widget.account.name}"?\n\nThe account and its transactions will be moved to "Trash Bin" in Settings and can be restored within 30 days.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(isThai ? 'ยกเลิก' : 'Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: negative),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(isThai ? 'ลบบัญชี (ย้ายลงถังขยะ)' : 'Delete (Move to Trash)'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await ref.read(accountsDaoProvider).softDeleteAccount(widget.account.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isThai
                ? 'ย้ายบัญชี "${widget.account.name}" ไปที่ถังขยะเรียบร้อยแล้ว'
                : 'Account "${widget.account.name}" moved to Trash Bin'),
          ),
        );
        Navigator.of(context).pop();
      }
    }
  }

  Future<void> _editAccount(bool isThai) async {
    final controller = TextEditingController(text: _accountName);
    String? editedIcon = _accountIcon;
    bool? confirmed;
    try {
      confirmed = await showAdaptiveFormModal<bool>(
      context: context,
      builder: (ctx, isBottomSheet) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final isDark = VaultTheme.isDark(ctx);
          final primaryText = VaultTheme.primaryText(ctx);
          final secondaryText = VaultTheme.secondaryText(ctx);
          final accent = VaultTheme.accent(ctx);

          return AdaptiveFormModalShell(
            isBottomSheet: isBottomSheet,
            title: isThai ? 'แก้ไขบัญชี' : 'Edit Account',
            leadingIcon: Icons.edit_outlined,
            maxDialogWidth: 460,
            body: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    InkWell(
                      onTap: () async {
                        final chosen = await AppIconSelector.show(context, currentIcon: editedIcon);
                        if (chosen != null) {
                          setDlgState(() => editedIcon = chosen);
                        }
                      },
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: isDark ? 0.18 : 0.12),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: accent.withValues(alpha: isDark ? 0.6 : 0.45),
                            width: 1.0,
                          ),
                        ),
                        child: Center(
                          child: editedIcon != null
                              ? CategoryIconHelper.buildIconWidget(
                                  editedIcon,
                                  size: 26,
                                  color: accent,
                                )
                              : Icon(
                                  Icons.account_balance,
                                  size: 26,
                                  color: accent,
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isThai ? 'ไอคอนประจำบัญชี' : 'Account Icon',
                            style: TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: primaryText,
                            ),
                          ),
                          Text(
                            isThai ? 'แตะที่กล่องเพื่อเปลี่ยนไอคอน' : 'Tap to change icon',
                            style: TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              fontSize: 11.5,
                              color: secondaryText,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: controller,
                  autofocus: true,
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 14,
                    color: primaryText,
                  ),
                  decoration: AdaptiveFormModalShell.inputDecoration(
                    ctx,
                    labelText: isThai ? 'ชื่อบัญชี' : 'Account Name',
                  ),
                ),
              ],
            ),
            footer: AdaptiveFormFooter(
              cancelLabel: isThai ? 'ยกเลิก' : 'Cancel',
              submitLabel: isThai ? 'บันทึก' : 'Save',
              onCancel: () => Navigator.of(ctx).pop(false),
              onSubmit: () {
                final trimmed = controller.text.trim();
                if (trimmed.isNotEmpty) {
                  Navigator.of(ctx).pop(true);
                }
              },
            ),
          );
        },
      ),
      );

      if (confirmed == true) {
        final trimmed = controller.text.trim();
        await ref.read(accountsDaoProvider).updateAccountName(widget.account.id, trimmed, icon: editedIcon);
        if (mounted) {
          setState(() {
            _accountName = trimmed;
            _accountIcon = editedIcon;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              duration: const Duration(seconds: 4),
              content: Text(isThai
                  ? 'แก้ไขข้อมูลบัญชี "$trimmed" สำเร็จ'
                  : 'Account "$trimmed" updated successfully'),
            ),
          );
        }
      }
    } finally {
      WidgetsBinding.instance.addPostFrameCallback((_) => controller.dispose());
    }
  }
}

