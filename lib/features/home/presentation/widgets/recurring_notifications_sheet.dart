import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/vault_theme.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../recurring/presentation/recurring_rule_dialog.dart';
import '../../../transactions/presentation/edit_transaction_dialog.dart';

class RecurringNotificationsSheet extends ConsumerStatefulWidget {
  const RecurringNotificationsSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: VaultTheme.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => const RecurringNotificationsSheet(),
    );
  }

  @override
  ConsumerState<RecurringNotificationsSheet> createState() =>
      _RecurringNotificationsSheetState();
}

class _RecurringNotificationsSheetState
    extends ConsumerState<RecurringNotificationsSheet> {
  bool _isLoading = true;
  List<({RecurringRule rule, DateTime projectedDate})> _upcoming = [];
  List<Transaction> _recent = [];
  Map<String, Account> _accountsMap = {};
  Map<String, Category> _categoriesMap = {};

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final db = ref.read(databaseProvider);
    final upcoming = await ref
        .read(recurringTransactionsDaoProvider)
        .getUpcoming30Days(windowDays: 7);
    final rawRecent = await (db.select(db.transactions)
          ..where((t) =>
              (t.tag.contains('recurring_auto') |
                  t.tag.contains('recurring_manual_confirmed') |
                  t.tag.contains('recurring_early_posted')) &
              t.deletedAt.isNull())
          ..orderBy([
            (t) => OrderingTerm.desc(t.transactionDate),
            (t) => OrderingTerm.desc(t.createdAt),
          ])
          ..limit(30))
        .get();

    final prefs = await SharedPreferences.getInstance();
    final dismissedIds =
        prefs.getStringList('dismissed_recurring_notification_ids')?.toSet() ??
            <String>{};
    final recent = rawRecent
        .where((tx) =>
            !dismissedIds.contains(tx.id) &&
            !(tx.tag?.contains('recurring_ack') ?? false))
        .toList();

    final accounts = await ref.read(accountsDaoProvider).getAllAccounts();
    final categories = await ref.read(categoriesDaoProvider).getAllCategories();

    if (!mounted) return;
    setState(() {
      _upcoming = List.of(upcoming);
      _recent = List.of(recent);
      _accountsMap = {for (final a in accounts) a.id: a};
      _categoriesMap = {for (final c in categories) c.id: c};
      _isLoading = false;
    });
  }

  /// Marks recurring notification transactions as acknowledged both locally and
  /// via the synced `tag` column (`recurring_ack`) so acknowledgement syncs
  /// across devices via Supabase without requiring a schema change.
  Future<void> _acknowledgeRecurringTransactions(List<Transaction> txs) async {
    if (txs.isEmpty) return;

    final prefs = await SharedPreferences.getInstance();
    final dismissed =
        prefs.getStringList('dismissed_recurring_notification_ids')?.toSet() ??
            <String>{};
    final db = ref.read(databaseProvider);
    final now = DateTime.now();

    await db.transaction(() async {
      for (final tx in txs) {
        dismissed.add(tx.id);
        final currentTag = tx.tag?.trim() ?? '';
        if (!currentTag.contains('recurring_ack')) {
          final nextTag =
              currentTag.isEmpty ? 'recurring_ack' : '$currentTag, recurring_ack';
          await (db.update(db.transactions)..where((t) => t.id.equals(tx.id)))
              .write(
            TransactionsCompanion(
              tag: Value(nextTag),
              updatedAt: Value(now),
            ),
          );
        }
      }
    });

    await prefs.setStringList(
      'dismissed_recurring_notification_ids',
      dismissed.toList(),
    );
    if (!mounted) return;
    final ackIds = txs.map((e) => e.id).toSet();
    setState(() {
      _recent.removeWhere((t) => ackIds.contains(t.id));
    });
    ref.read(transactionsVersionProvider.notifier).state++;
  }

  Future<bool> _confirmAndDeleteRule(RecurringRule rule) async {
    final l10n = AppLocalizations.of(context)!;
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
            child: Text(l10n.cancel),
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
    if (confirm != true) return false;
    await ref.read(recurringTransactionsDaoProvider).deleteRule(rule.id);
    return true;
  }

  void _finalizeRuleDeletion(RecurringRule rule) {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    setState(() {
      _upcoming.removeWhere((e) => e.rule.id == rule.id);
    });
    ref.read(transactionsVersionProvider.notifier).state++;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.recurringNotificationRuleDeleted(rule.title))),
    );
  }

  Future<bool> _confirmAndDeleteTransaction(
    Transaction tx,
    String displayTitle,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: VaultTheme.surface(ctx),
        title: Text(
          l10n.recurringNotificationDeleteTxTitle,
          style: TextStyle(color: VaultTheme.primaryText(ctx)),
        ),
        content: Text(
          l10n.recurringNotificationDeleteTxConfirm(displayTitle),
          style: TextStyle(color: VaultTheme.secondaryText(ctx)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: VaultTheme.negative(ctx),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
    if (confirm != true) return false;
    await ref.read(transactionsDaoProvider).softDeleteTransaction(tx.id);
    return true;
  }

  void _finalizeTransactionDeletion(Transaction tx, String displayTitle) {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    setState(() {
      _recent.removeWhere((t) => t.id == tx.id);
    });
    ref.read(transactionsVersionProvider.notifier).state++;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.recurringNotificationTxDeleted(displayTitle))),
    );
  }

  Future<void> _showUpcomingRuleActionMenu(RecurringRule rule) async {
    final l10n = AppLocalizations.of(context)!;
    final negative = VaultTheme.negative(context);
    final action = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      backgroundColor: VaultTheme.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  rule.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: VaultTheme.primaryText(ctx),
                  ),
                ),
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: Icon(
                Icons.edit_outlined,
                color: VaultTheme.primaryText(ctx),
              ),
              title: Text(
                l10n.recurringEdit,
                style: TextStyle(
                  fontFamily: VaultTheme.fontFamily,
                  color: VaultTheme.primaryText(ctx),
                ),
              ),
              onTap: () => Navigator.of(ctx).pop('edit'),
            ),
            ListTile(
              leading: Icon(Icons.delete_outline_rounded, color: negative),
              title: Text(
                l10n.recurringDelete,
                style: TextStyle(
                  fontFamily: VaultTheme.fontFamily,
                  color: negative,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onTap: () => Navigator.of(ctx).pop('delete'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );

    if (!mounted || action == null) return;
    if (action == 'edit') {
      final edited = await RecurringRuleDialog.show(context, rule: rule);
      if (edited == true && mounted) {
        ref.read(transactionsVersionProvider.notifier).state++;
        await _loadData();
      }
    } else if (action == 'delete') {
      final deleted = await _confirmAndDeleteRule(rule);
      if (deleted) {
        _finalizeRuleDeletion(rule);
      }
    }
  }

  Future<void> _showRecentTransactionActionMenu(
    Transaction tx,
    String displayTitle,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final negative = VaultTheme.negative(context);
    final action = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      backgroundColor: VaultTheme.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  displayTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: VaultTheme.primaryText(ctx),
                  ),
                ),
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: Icon(
                Icons.edit_outlined,
                color: VaultTheme.primaryText(ctx),
              ),
              title: Text(
                l10n.recurringNotificationEditTransaction,
                style: TextStyle(
                  fontFamily: VaultTheme.fontFamily,
                  color: VaultTheme.primaryText(ctx),
                ),
              ),
              onTap: () => Navigator.of(ctx).pop('edit'),
            ),
            ListTile(
              leading: Icon(Icons.delete_outline_rounded, color: negative),
              title: Text(
                l10n.recurringNotificationDeleteTransaction,
                style: TextStyle(
                  fontFamily: VaultTheme.fontFamily,
                  color: negative,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onTap: () => Navigator.of(ctx).pop('delete'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );

    if (!mounted || action == null) return;
    if (action == 'edit') {
      final changed = await EditTransactionDialog.show(context, tx);
      if (changed == true && mounted) {
        ref.read(transactionsVersionProvider.notifier).state++;
        await _loadData();
      }
    } else if (action == 'delete') {
      final deleted = await _confirmAndDeleteTransaction(tx, displayTitle);
      if (deleted) {
        _finalizeTransactionDeletion(tx, displayTitle);
      }
    }
  }

  Future<void> _showEarlyPostRecurringDialog(
    RecurringRule rule,
    DateTime scheduledDueDate,
  ) async {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dueDay = DateTime(
      scheduledDueDate.year,
      scheduledDueDate.month,
      scheduledDueDate.day,
    );
    final isDueOrPast = dueDay.isBefore(today) || dueDay.isAtSameMomentAs(today);
    final ruleNote = rule.note ?? '';
    final isAccruedRule = ruleNote.contains('[accrued]');
    final hasPrevMonth = ruleNote.contains('[work_period:prev_month]');

    String? displayWorkPeriod;
    if (rule.transactionType == 'income') {
      if (hasPrevMonth || isAccruedRule) {
        final prev =
            DateTime(scheduledDueDate.year, scheduledDueDate.month - 1, 1);
        displayWorkPeriod =
            '${prev.year}-${prev.month.toString().padLeft(2, '0')}';
      } else if (ruleNote.contains('[work_period:same_month]')) {
        displayWorkPeriod =
            '${scheduledDueDate.year}-${scheduledDueDate.month.toString().padLeft(2, '0')}';
      }
    }

    DateTime selectedDate = DateTime.now();
    final amountCtrl = TextEditingController(
      text: (rule.amountSatang / 100).toStringAsFixed(2),
    );
    final noteCtrl = TextEditingController(text: rule.title);
    final sourceAccountId = rule.sourceAccountId;
    final categoryId = rule.categoryId;

    try {
      await showDialog<void>(
        context: context,
        builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final sourceAcc = _accountsMap[sourceAccountId];
          final cat = _categoriesMap[categoryId];

          return AlertDialog(
            backgroundColor: VaultTheme.surface(ctx),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(
              children: [
                Icon(
                  isDueOrPast
                      ? Icons.check_circle_outline_rounded
                      : Icons.schedule_send_rounded,
                  color: isDueOrPast
                      ? Colors.orangeAccent
                      : VaultTheme.accent(context),
                  size: 24,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isDueOrPast
                        ? (isThai
                            ? 'ยืนยันบันทึกรายการประจำ'
                            : 'Confirm Recurring Transaction')
                        : (isThai ? 'ลงบัญชีก่อนกำหนด' : 'Post Early & Edit'),
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isDueOrPast
                        ? (isThai
                            ? 'รอบกำหนดการ: ${DateFormat('d MMMM yyyy', 'th').format(scheduledDueDate)}\nรายการนี้ถึงกำหนดบันทึกแล้ว คุณสามารถตรวจสอบจำนวนเงินและกดยืนยันบันทึกได้ทันที'
                            : 'Scheduled: ${DateFormat('d MMM yyyy').format(scheduledDueDate)}\nThis item is due. Please review details and confirm.')
                        : (isThai
                            ? 'รอบกำหนดการเดิม: ${DateFormat('d MMMM yyyy', 'th').format(scheduledDueDate)}\nระบบจะบันทึกรายการในวันที่คุณระบุ และข้ามรอบของกำหนดการนี้ไปรอบถัดไปทันที'
                            : 'Scheduled: ${DateFormat('d MMM yyyy').format(scheduledDueDate)}\nThis will record the transaction now and skip this cycle in schedule.'),
                    style: TextStyle(
                      fontSize: 12,
                      color: VaultTheme.secondaryText(context),
                    ),
                  ),
                  if (isAccruedRule) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.amber.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.amber.shade300),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.hourglass_top_rounded,
                            color: Colors.amber,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              isThai
                                  ? '⏳ ระบบจะบันทึกเป็น "รายรับค้างรับ" (สถานะรอรับจริง)\nรอบเดือนงาน: ${displayWorkPeriod ?? "เดือนก่อนหน้า (N-1)"}'
                                  : '⏳ Recorded as "Accrued Income"\nWork Period: ${displayWorkPeriod ?? "Previous Month (N-1)"}',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: VaultTheme.isDark(context)
                                    ? Colors.amber.shade200
                                    : Colors.brown.shade800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  InkWell(
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: selectedDate,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2035),
                      );
                      if (picked != null) {
                        setDialogState(() => selectedDate = picked);
                      }
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        border: Border.all(color: Colors.grey.shade400),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.calendar_today_rounded, size: 18),
                          const SizedBox(width: 8),
                          Text(
                            isThai
                                ? 'วันที่บันทึก: ${DateFormat('d MMMM yyyy', 'th').format(selectedDate)}'
                                : 'Date: ${DateFormat('d MMM yyyy').format(selectedDate)}',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            isThai ? 'เปลี่ยน' : 'Change',
                            style: TextStyle(
                              fontSize: 12,
                              color: VaultTheme.accent(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: amountCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: isThai ? 'จำนวนเงิน (บาท)' : 'Amount (THB)',
                      border: const OutlineInputBorder(),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: noteCtrl,
                    decoration: InputDecoration(
                      labelText:
                          isThai ? 'บันทึกย่อ / รายละเอียด' : 'Note / Title',
                      border: const OutlineInputBorder(),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (sourceAcc != null)
                    Text(
                      '${isThai ? "บัญชี: " : "Account: "}${sourceAcc.name}${cat != null ? " • ${isThai ? 'หมวดหมู่' : 'Category'}: ${isThai ? cat.nameTh : cat.nameEn}" : ""}',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: VaultTheme.secondaryText(context),
                      ),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogCtx).pop(),
                child: Text(isThai ? 'ยกเลิก' : 'Cancel'),
              ),
              FilledButton(
                onPressed: () async {
                  final amtDouble =
                      double.tryParse(amountCtrl.text.replaceAll(',', '')) ?? 0;
                  final amtSatang = (amtDouble * 100).round();
                  if (amtSatang <= 0) return;

                  Navigator.of(dialogCtx).pop();

                  await ref
                      .read(recurringTransactionsDaoProvider)
                      .postCustomOccurrence(
                        ruleId: rule.id,
                        scheduledDueDate: scheduledDueDate,
                        actualDate: selectedDate,
                        amountSatang: amtSatang,
                        note: noteCtrl.text.trim().isEmpty
                            ? rule.title
                            : noteCtrl.text.trim(),
                        sourceAccountId: sourceAccountId,
                        destinationAccountId: rule.destinationAccountId,
                        categoryId: categoryId,
                      );

                  if (!mounted) return;
                  ref.read(transactionsVersionProvider.notifier).state++;
                  await _loadData();
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(isThai
                            ? 'บันทึกรายการ "${rule.title}" เรียบร้อยแล้ว (เลื่อนรอบถัดไปแล้ว)'
                            : 'Posted "${rule.title}" early! Next cycle updated.'),
                      ),
                    );
                  }
                },
                child: Text(isThai ? 'บันทึกลงบัญชีทันที' : 'Post Now'),
              ),
            ],
          );
        },
      ),
      );
    } finally {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        amountCtrl.dispose();
        noteCtrl.dispose();
      });
    }
  }

  Widget _buildSwipeDeleteBackground({
    required BuildContext context,
    required double borderRadius,
    required EdgeInsetsGeometry margin,
  }) {
    return Container(
      margin: margin,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      alignment: Alignment.centerRight,
      decoration: BoxDecoration(
        color: VaultTheme.negative(context),
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      child: const Icon(
        Icons.delete_outline_rounded,
        color: Colors.white,
        size: 24,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final isDark = VaultTheme.isDark(context);

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.45,
      maxChildSize: 0.95,
      expand: false,
      builder: (innerCtx, scrollController) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade400,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          const Icon(
                            Icons.notifications_active_rounded,
                            color: Colors.amber,
                            size: 22,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              isThai
                                  ? 'การแจ้งเตือนรายการประจำ'
                                  : 'Recurring Notifications',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: VaultTheme.primaryText(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 20),
                      tooltip: isThai ? 'ปิด' : 'Close',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Divider(height: 1),
                Expanded(
                  child: _isLoading
                      ? const Center(child: CircularProgressIndicator())
                      : ListView(
                          controller: scrollController,
                          children: [
                            // SECTION 1: รายการประจำที่บันทึกแล้วล่าสุด
                            Padding(
                              padding: const EdgeInsets.only(top: 12, bottom: 8),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.history_rounded,
                                    size: 18,
                                    color: Colors.green,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      isThai
                                          ? 'รายการประจำที่บันทึกแล้วล่าสุด'
                                          : 'Recently posted recurring transactions',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.bold,
                                        color: VaultTheme.primaryText(context),
                                      ),
                                    ),
                                  ),
                                  if (_recent.isNotEmpty)
                                    TextButton(
                                      style: TextButton.styleFrom(
                                        visualDensity: VisualDensity.compact,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                        ),
                                      ),
                                      onPressed: () =>
                                          _acknowledgeRecurringTransactions(
                                        List.of(_recent),
                                      ),
                                      child: Text(
                                        isThai ? 'รับทราบทั้งหมด' : 'Clear all',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          color: Colors.green,
                                        ),
                                      ),
                                    ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 1.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color:
                                          Colors.green.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      '${_recent.length}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.green,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (_recent.isEmpty)
                              Container(
                                padding: const EdgeInsets.all(16),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: VaultTheme.surface(context),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: Colors.grey.withValues(alpha: 0.2),
                                  ),
                                ),
                                child: Text(
                                  isThai
                                      ? 'ยังไม่มีรายการประจำที่บันทึกแล้ว'
                                      : 'No posted recurring transactions yet',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: VaultTheme.secondaryText(context),
                                  ),
                                ),
                              )
                            else
                              ..._recent.map((tx) {
                                final isIncome = tx.transactionType == 'income';
                                final isTransfer =
                                    tx.transactionType == 'transfer';
                                final amountStr = Money(tx.amountThbSatang)
                                    .format(symbol: '฿');
                                final dateStr = DateFormat('dd/MM/yyyy')
                                    .format(tx.transactionDate.toLocal());
                                final isEarly =
                                    tx.tag == 'recurring_early_posted';
                                final displayTitle =
                                    tx.note?.isNotEmpty == true
                                        ? tx.note!
                                        : (isThai
                                            ? 'รายการประจำ'
                                            : 'Recurring item');

                                return Dismissible(
                                  key: ValueKey('recent_tx_${tx.id}'),
                                  direction: DismissDirection.endToStart,
                                  background: _buildSwipeDeleteBackground(
                                    context: context,
                                    borderRadius: 10,
                                    margin: const EdgeInsets.only(bottom: 6),
                                  ),
                                  confirmDismiss: (_) =>
                                      _confirmAndDeleteTransaction(
                                    tx,
                                    displayTitle,
                                  ),
                                  onDismissed: (_) =>
                                      _finalizeTransactionDeletion(
                                    tx,
                                    displayTitle,
                                  ),
                                  child: Card(
                                    margin: const EdgeInsets.only(bottom: 6),
                                    elevation: 0,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                      side: BorderSide(
                                        color:
                                            Colors.grey.withValues(alpha: 0.15),
                                      ),
                                    ),
                                    child: ListTile(
                                      dense: true,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 0,
                                      ),
                                      onLongPress: () =>
                                          _showRecentTransactionActionMenu(
                                        tx,
                                        displayTitle,
                                      ),
                                      leading: CircleAvatar(
                                        radius: 15,
                                        backgroundColor: (isIncome
                                                ? Colors.green
                                                : Colors.redAccent)
                                            .withValues(alpha: 0.12),
                                        child: Icon(
                                          isIncome
                                              ? Icons.arrow_downward_rounded
                                              : (isTransfer
                                                  ? Icons.swap_horiz_rounded
                                                  : Icons.arrow_upward_rounded),
                                          color: isIncome
                                              ? Colors.green
                                              : Colors.redAccent,
                                          size: 16,
                                        ),
                                      ),
                                      title: Text(
                                        displayTitle,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      subtitle: Text(
                                        '$dateStr • ${isEarly ? (isThai ? "บันทึกล่วงหน้า" : "Early posted") : (isThai ? "สร้างอัตโนมัติ" : "Auto-posted")}',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color:
                                              VaultTheme.secondaryText(context),
                                        ),
                                      ),
                                      trailing: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            '${isIncome ? '+' : '-'}$amountStr',
                                            style: TextStyle(
                                              fontFamily: VaultTheme.fontFamily,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 13,
                                              color: isIncome
                                                  ? Colors.green
                                                  : Colors.redAccent,
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          IconButton(
                                            icon: const Icon(
                                              Icons.check_circle_outline,
                                              size: 20,
                                              color: Colors.grey,
                                            ),
                                            tooltip: isThai
                                                ? 'รับทราบและนำออกจากแจ้งเตือน'
                                                : 'Acknowledge',
                                            visualDensity:
                                                VisualDensity.compact,
                                            padding: EdgeInsets.zero,
                                            constraints: const BoxConstraints(
                                              minWidth: 32,
                                              minHeight: 32,
                                            ),
                                            onPressed: () =>
                                                _acknowledgeRecurringTransactions(
                                              [tx],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              }),

                            const SizedBox(height: 18),

                            // SECTION 2: รายการใน 7 วันข้างหน้า
                            Padding(
                              padding:
                                  const EdgeInsets.only(top: 14, bottom: 8),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.calendar_month_outlined,
                                    size: 18,
                                    color: Colors.blueAccent,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      isThai
                                          ? 'รายการที่จะมาถึงใน 7 วันข้างหน้า'
                                          : 'Upcoming in next 7 days',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.bold,
                                        color: VaultTheme.primaryText(context),
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 1.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.blueAccent
                                          .withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      '${_upcoming.length}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.blueAccent,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (_upcoming.isEmpty)
                              Container(
                                padding: const EdgeInsets.all(16),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: VaultTheme.surface(context),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: Colors.grey.withValues(alpha: 0.2),
                                  ),
                                ),
                                child: Text(
                                  isThai
                                      ? 'ไม่มีรายการประจำใน 7 วันข้างหน้า'
                                      : 'No upcoming items in the next 7 days',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: VaultTheme.secondaryText(context),
                                  ),
                                ),
                              )
                            else
                              ..._upcoming.map((item) {
                                final rule = item.rule;
                                final dueDate = item.projectedDate;
                                final now = DateTime.now();
                                final today =
                                    DateTime(now.year, now.month, now.day);
                                final dueDay = DateTime(
                                  dueDate.year,
                                  dueDate.month,
                                  dueDate.day,
                                );
                                final daysDiff =
                                    dueDay.difference(today).inDays;
                                final daysText = daysDiff < 0
                                    ? (isThai
                                        ? 'เลยกำหนด ${-daysDiff} วัน'
                                        : '${-daysDiff}d overdue')
                                    : daysDiff == 0
                                        ? (isThai ? 'วันนี้' : 'Today')
                                        : daysDiff == 1
                                            ? (isThai ? 'พรุ่งนี้' : 'Tomorrow')
                                            : (isThai
                                                ? 'อีก $daysDiff วัน'
                                                : 'in $daysDiff days');
                                final dateFormatted = DateFormat(
                                  'd MMM',
                                  isThai ? 'th' : 'en_US',
                                ).format(dueDate);
                                final isIncome =
                                    rule.transactionType == 'income';
                                final isTransfer =
                                    rule.transactionType == 'transfer';
                                final amountColor = isIncome
                                    ? Colors.green
                                    : (isTransfer
                                        ? Colors.blueGrey
                                        : Colors.redAccent);
                                final sourceAcc =
                                    _accountsMap[rule.sourceAccountId];
                                final destAcc = isTransfer &&
                                        rule.destinationAccountId != null
                                    ? _accountsMap[rule.destinationAccountId]
                                    : null;

                                return Dismissible(
                                  key: ValueKey(
                                    'upcoming_rule_${rule.id}_${dueDate.toIso8601String()}',
                                  ),
                                  direction: DismissDirection.endToStart,
                                  background: _buildSwipeDeleteBackground(
                                    context: context,
                                    borderRadius: 12,
                                    margin: const EdgeInsets.only(bottom: 8),
                                  ),
                                  confirmDismiss: (_) =>
                                      _confirmAndDeleteRule(rule),
                                  onDismissed: (_) =>
                                      _finalizeRuleDeletion(rule),
                                  child: Card(
                                    margin: const EdgeInsets.only(bottom: 8),
                                    elevation: 0.5,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      side: BorderSide(
                                        color:
                                            Colors.grey.withValues(alpha: 0.2),
                                      ),
                                    ),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(12),
                                      onTap: () =>
                                          _showEarlyPostRecurringDialog(
                                        rule,
                                        dueDate,
                                      ),
                                      onLongPress: () =>
                                          _showUpcomingRuleActionMenu(rule),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 10,
                                        ),
                                        child: Row(
                                          children: [
                                            CircleAvatar(
                                              radius: 17,
                                              backgroundColor: amountColor
                                                  .withValues(alpha: 0.12),
                                              child: Icon(
                                                isIncome
                                                    ? Icons
                                                        .arrow_downward_rounded
                                                    : (isTransfer
                                                        ? Icons
                                                            .swap_horiz_rounded
                                                        : Icons
                                                            .arrow_upward_rounded),
                                                color: amountColor,
                                                size: 18,
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Row(
                                                    children: [
                                                      Expanded(
                                                        child: Text(
                                                          rule.title,
                                                          style:
                                                              const TextStyle(
                                                            fontWeight:
                                                                FontWeight.bold,
                                                            fontSize: 13.5,
                                                          ),
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                        ),
                                                      ),
                                                      const SizedBox(width: 4),
                                                      Container(
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                          horizontal: 5,
                                                          vertical: 1.5,
                                                        ),
                                                        decoration:
                                                            BoxDecoration(
                                                          color: rule.autoPost
                                                              ? (isDark
                                                                  ? Colors.green
                                                                      .withValues(
                                                                          alpha:
                                                                              0.25)
                                                                  : Colors.green
                                                                      .withValues(
                                                                          alpha:
                                                                              0.12))
                                                              : (isDark
                                                                  ? Colors.amber
                                                                      .withValues(
                                                                          alpha:
                                                                              0.25)
                                                                  : Colors.amber
                                                                      .withValues(
                                                                          alpha:
                                                                              0.18)),
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(4),
                                                        ),
                                                        child: Text(
                                                          rule.autoPost
                                                              ? 'Auto'
                                                              : (isThai
                                                                  ? 'รอยืนยัน'
                                                                  : 'Manual'),
                                                          style: TextStyle(
                                                            fontSize: 9.5,
                                                            fontWeight:
                                                                FontWeight.bold,
                                                            color: rule.autoPost
                                                                ? (isDark
                                                                    ? Colors
                                                                        .greenAccent
                                                                    : Colors
                                                                        .green
                                                                        .shade800)
                                                                : (isDark
                                                                    ? Colors
                                                                        .amber
                                                                        .shade300
                                                                    : Colors
                                                                        .brown
                                                                        .shade800),
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                  const SizedBox(height: 3),
                                                  Text(
                                                    '$daysText ($dateFormatted)${sourceAcc != null ? " • ${isTransfer && destAcc != null ? '${sourceAcc.name} → ${destAcc.name}' : sourceAcc.name}" : ""}',
                                                    style: TextStyle(
                                                      fontSize: 11.5,
                                                      color: VaultTheme
                                                          .secondaryText(
                                                        context,
                                                      ),
                                                    ),
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.end,
                                              children: [
                                                Text(
                                                  '${isIncome ? '+' : (isTransfer ? '' : '-')}${Money(rule.amountSatang).format(symbol: '฿')}',
                                                  style: TextStyle(
                                                    fontFamily:
                                                        VaultTheme.fontFamily,
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 13.5,
                                                    color: amountColor,
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Text(
                                                      daysDiff <= 0
                                                          ? (isThai
                                                              ? 'กดยืนยัน'
                                                              : 'Confirm')
                                                          : (isThai
                                                              ? 'แตะเพื่อลงล่วงหน้า'
                                                              : 'Tap to post'),
                                                      style: TextStyle(
                                                        fontSize: 10,
                                                        color: daysDiff <= 0
                                                            ? (isDark
                                                                ? Colors.amber
                                                                    .shade300
                                                                : Colors.orange
                                                                    .shade800)
                                                            : VaultTheme.accent(
                                                                context,
                                                              ),
                                                        fontWeight:
                                                            daysDiff <= 0
                                                                ? FontWeight
                                                                    .bold
                                                                : FontWeight
                                                                    .w600,
                                                      ),
                                                    ),
                                                    const SizedBox(width: 2),
                                                    Icon(
                                                      daysDiff <= 0
                                                          ? Icons
                                                              .arrow_forward_rounded
                                                          : Icons
                                                              .chevron_right_rounded,
                                                      size: 14,
                                                      color: daysDiff <= 0
                                                          ? (isDark
                                                              ? Colors.amber
                                                                  .shade300
                                                              : Colors.orange
                                                                  .shade800)
                                                          : VaultTheme.accent(
                                                              context,
                                                            ),
                                                    ),
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }),

                            const SizedBox(height: 16),
                          ],
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
