import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/database/daos/accounts_dao.dart';
import '../../../../core/database/daos/investments_dao.dart';
import '../../../../core/database/daos/transactions_dao.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/vault_theme.dart';

class TrashBinScreen extends ConsumerStatefulWidget {
  final int initialTab;

  const TrashBinScreen({
    super.key,
    this.initialTab = 0,
  });

  @override
  ConsumerState<TrashBinScreen> createState() => _TrashBinScreenState();
}

class _TrashBinScreenState extends ConsumerState<TrashBinScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this, initialIndex: widget.initialTab);
    _cleanupExpired();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _cleanupExpired() async {
    final accDao = ref.read(accountsDaoProvider);
    final invDao = ref.read(investmentsDaoProvider);
    final txDao = ref.read(transactionsDaoProvider);
    await accDao.cleanupExpiredDeletedAccounts();
    await invDao.cleanupExpiredDeletedAssets();
    await txDao.cleanupExpiredDeletedTransactions();
  }

  Future<void> _confirmRestore(Account account) async {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isThai ? 'กู้คืนบัญชี' : 'Restore Account'),
        content: Text(
          isThai
              ? 'คุณต้องการกู้คืนบัญชี "${account.name}" พร้อมรายการธุรกรรมทั้งหมดกลับมาใช่หรือไม่?'
              : 'Restore account "${account.name}" and all associated transactions?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(isThai ? 'ยกเลิก' : 'Cancel')),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(isThai ? 'กู้คืนบัญชี' : 'Restore Account'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await ref.read(accountsDaoProvider).restoreAccount(account.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(isThai ? 'กู้คืนบัญชี "${account.name}" สำเร็จแล้ว' : 'Account "${account.name}" restored successfully')),
        );
        setState(() {});
      }
    }
  }

  Future<void> _confirmPermanentDelete(Account account) async {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isThai ? 'ลบบัญชีถาวร' : 'Permanently Delete Account'),
        content: Text(
          isThai
              ? 'คำเตือน: การลบบัญชี "${account.name}" ถาวร จะลบข้อมูลบัญชีและรายการธุรกรรมทั้งหมดทิ้งทันที และไม่สามารถกู้คืนได้อีก\n\nคุณแน่ใจหรือไม่?'
              : 'Warning: Permanently deleting account "${account.name}" will immediately remove all account records and transaction history. This cannot be undone.\n\nAre you sure?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(isThai ? 'ยกเลิก' : 'Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: VaultTheme.negative(ctx)),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(isThai ? 'ลบถาวรทันที' : 'Delete Permanently'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await ref.read(accountsDaoProvider).permanentlyDeleteAccount(account.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(isThai ? 'ลบบัญชี "${account.name}" ถาวรเรียบร้อยแล้ว' : 'Account "${account.name}" permanently deleted')),
        );
        setState(() {});
      }
    }
  }

  Future<void> _confirmRestoreAsset(Asset asset) async {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isThai ? 'กู้คืนหุ้น / สินทรัพย์' : 'Restore Asset'),
        content: Text(
          isThai
              ? 'คุณต้องการกู้คืนสินทรัพย์ "${asset.symbol} - ${asset.name}" กลับมายังพอร์ตลงทุนใช่หรือไม่?'
              : 'Restore asset "${asset.symbol} - ${asset.name}" back to investment portfolio?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(isThai ? 'ยกเลิก' : 'Cancel')),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(isThai ? 'กู้คืนสินทรัพย์' : 'Restore Asset'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await ref.read(investmentsDaoProvider).restoreAsset(asset.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(isThai ? 'กู้คืนสินทรัพย์ "${asset.symbol}" เรียบร้อยแล้ว' : 'Asset "${asset.symbol}" restored successfully')),
        );
        setState(() {});
      }
    }
  }

  Future<void> _confirmPermanentDeleteAsset(Asset asset) async {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isThai ? 'ลบหุ้น / สินทรัพย์ถาวร' : 'Permanently Delete Asset'),
        content: Text(
          isThai
              ? 'คำเตือน: การลบสินทรัพย์ "${asset.symbol} - ${asset.name}" ถาวร จะลบข้อมูลราคาและประวัติ Lot ทั้งหมดทิ้งทันที และไม่สามารถกู้คืนได้อีก\n\nคุณแน่ใจหรือไม่?'
              : 'Warning: Permanently deleting asset "${asset.symbol} - ${asset.name}" will immediately remove all price and lot history. This cannot be undone.\n\nAre you sure?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(isThai ? 'ยกเลิก' : 'Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: VaultTheme.negative(ctx)),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(isThai ? 'ลบถาวรทันที' : 'Delete Permanently'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await ref.read(investmentsDaoProvider).permanentlyDeleteAsset(asset.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(isThai ? 'ลบสินทรัพย์ "${asset.symbol}" ถาวรเรียบร้อยแล้ว' : 'Asset "${asset.symbol}" permanently deleted')),
        );
        setState(() {});
      }
    }
  }

  String _formatAssetType(String type, bool isThai) {
    switch (type) {
      case 'thai_stock':
        return isThai ? 'หุ้นไทย' : 'Thai Stock';
      case 'foreign_stock':
      case 'stock_foreign':
        return isThai ? 'หุ้นต่างประเทศ' : 'Foreign Stock';
      case 'crypto':
        return isThai ? 'คริปโต' : 'Crypto';
      case 'gold':
        return isThai ? 'ทองคำ' : 'Gold';
      case 'mutual_fund':
        return isThai ? 'กองทุนรวม' : 'Mutual Fund';
      case 'bond':
        return isThai ? 'พันธบัตร' : 'Bond';
      default:
        return type;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final isDark = VaultTheme.isDark(context);
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final accent = VaultTheme.accent(context);
    final hairlineColor = VaultTheme.border(context).withValues(alpha: isDark ? 0.45 : 0.65);

    final accDao = ref.watch(accountsDaoProvider);
    final invDao = ref.watch(investmentsDaoProvider);
    final txDao = ref.watch(transactionsDaoProvider);

    return Scaffold(
      backgroundColor: VaultTheme.background(context),
      appBar: AppBar(
        backgroundColor: VaultTheme.background(context),
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          isThai ? 'ถังขยะ (กู้คืนข้อมูล)' : 'Trash Bin (Restore Data)',
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: primaryText,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(44),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TabBar(
                controller: _tabController,
                indicatorColor: accent,
                labelColor: accent,
                unselectedLabelColor: secondaryText,
                indicatorSize: TabBarIndicatorSize.tab,
                tabAlignment: TabAlignment.fill,
                dividerHeight: 0,
                labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                labelStyle: const TextStyle(
                  fontFamily: VaultTheme.fontFamily,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
                tabs: [
                  Tab(height: 42, text: isThai ? 'รายการ' : 'Transactions'),
                  Tab(height: 42, text: isThai ? 'บัญชี' : 'Accounts'),
                  Tab(height: 42, text: isThai ? 'หุ้น / สินทรัพย์' : 'Assets'),
                ],
              ),
              Divider(height: 1, thickness: 0.7, color: hairlineColor),
            ],
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: TabBarView(
          controller: _tabController,
          children: [
            _buildTransactionsTab(txDao, isThai),
            _buildAccountsTab(accDao, isThai),
            _buildAssetsTab(invDao, isThai),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, {required String title, required String subtitle}) {
    final secondaryText = VaultTheme.secondaryText(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.delete_outline_rounded, size: 56, color: VaultTheme.mutedText(context)),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: VaultTheme.fontFamily,
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: VaultTheme.primaryText(context),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: VaultTheme.fontFamily,
                fontSize: 12.5,
                color: secondaryText,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDaysLeftBadge(BuildContext context, int daysRemaining, bool isThai) {
    final isDark = VaultTheme.isDark(context);
    final badgeColor = daysRemaining <= 7
        ? VaultTheme.negative(context)
        : (isDark ? Colors.amber.shade300 : Colors.amber.shade900);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: badgeColor.withValues(alpha: isDark ? 0.20 : 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        isThai ? 'เหลือ $daysRemaining วัน' : '$daysRemaining days left',
        style: TextStyle(
          fontFamily: VaultTheme.fontFamily,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: badgeColor,
        ),
      ),
    );
  }

  Widget _buildTrashActionRow(
    BuildContext context, {
    required bool isThai,
    required VoidCallback onPermanentDelete,
    required VoidCallback onRestore,
  }) {
    final isDark = VaultTheme.isDark(context);
    final dangerColor = VaultTheme.negative(context);
    final restoreColor = VaultTheme.positive(context);

    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: dangerColor,
            side: BorderSide(color: dangerColor.withValues(alpha: 0.45), width: 0.8),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            visualDensity: VisualDensity.compact,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          icon: const Icon(Icons.delete_forever_rounded, size: 15),
          label: Text(
            isThai ? 'ลบถาวร' : 'Delete',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
          onPressed: onPermanentDelete,
        ),
        const SizedBox(width: 8),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: restoreColor.withValues(alpha: isDark ? 0.24 : 0.14),
            foregroundColor: restoreColor,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            visualDensity: VisualDensity.compact,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          icon: const Icon(Icons.restore_rounded, size: 15),
          label: Text(
            isThai ? 'กู้คืน' : 'Restore',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
          onPressed: onRestore,
        ),
      ],
    );
  }

  Widget _buildTransactionsTab(TransactionsDao txDao, bool isThai) {
    final dateFormat = DateFormat('d MMM yyyy', isThai ? 'th' : 'en_US');

    return FutureBuilder<List<Transaction>>(
      future: txDao.getDeletedTransactions(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final deletedTxs = snapshot.data ?? [];
        if (deletedTxs.isEmpty) {
          return _buildEmptyState(
            context,
            title: isThai ? 'ไม่มีรายการในถังขยะ' : 'No transactions in trash',
            subtitle: isThai
                ? 'รายการที่ถูกลบจะถูกเก็บไว้ที่นี่ 30 วันก่อนลบถาวร'
                : 'Deleted transactions are kept here for 30 days',
          );
        }

        final now = DateTime.now();
        final isDark = VaultTheme.isDark(context);
        final primaryText = VaultTheme.primaryText(context);
        final secondaryText = VaultTheme.secondaryText(context);
        final hairlineColor = VaultTheme.border(context).withValues(alpha: isDark ? 0.45 : 0.65);

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 12, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          isThai ? '${deletedTxs.length} รายการในถังขยะ' : '${deletedTxs.length} items in trash',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: secondaryText),
                        ),
                      ),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: VaultTheme.negative(context),
                          visualDensity: VisualDensity.compact,
                        ),
                        icon: const Icon(Icons.delete_sweep_rounded, size: 18),
                        label: Text(
                          isThai ? 'ล้างถังขยะ' : 'Empty Trash',
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                        ),
                        onPressed: () async {
                          final confirm = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: Text(isThai ? 'ล้างถังขยะ' : 'Empty Trash'),
                              content: Text(
                                isThai
                                    ? 'คุณต้องการลบรายการทั้งหมด ${deletedTxs.length} รายการในถังขยะอย่างถาวรใช่หรือไม่? ไม่สามารถกู้คืนได้อีก'
                                    : 'Permanently delete all ${deletedTxs.length} transactions in trash? This cannot be undone.',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.of(ctx).pop(false),
                                  child: Text(isThai ? 'ยกเลิก' : 'Cancel'),
                                ),
                                FilledButton(
                                  style: FilledButton.styleFrom(backgroundColor: VaultTheme.negative(ctx)),
                                  onPressed: () => Navigator.of(ctx).pop(true),
                                  child: Text(isThai ? 'ลบถาวรทั้งหมด' : 'Delete All'),
                                ),
                              ],
                            ),
                          );
                          if (confirm == true && mounted) {
                            for (final tx in deletedTxs) {
                              await txDao.permanentlyDeleteTransaction(tx.id);
                            }
                            if (mounted) setState(() {});
                          }
                        },
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, thickness: 0.7, color: hairlineColor),
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                    itemCount: deletedTxs.length,
                    separatorBuilder: (_, _) => Divider(height: 1, thickness: 0.6, color: hairlineColor),
                    itemBuilder: (context, index) {
                      final tx = deletedTxs[index];
                      final deletedDate = tx.deletedAt ?? now;
                      final daysRemaining = (30 - now.difference(deletedDate).inDays).clamp(0, 30);
                      final isExpense = tx.transactionType == 'expense';
                      final amountColor = isExpense ? VaultTheme.negative(context) : VaultTheme.positive(context);
                      final amountPrefix = isExpense ? '-' : '+';

                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        tx.note?.isNotEmpty == true
                                            ? tx.note!
                                            : (isThai ? '(ไม่มีหมายเหตุ)' : '(no note)'),
                                        style: TextStyle(
                                          fontFamily: VaultTheme.fontFamily,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 14,
                                          color: primaryText,
                                        ),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 3),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 4,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        children: [
                                          Text(
                                            dateFormat.format(tx.transactionDate),
                                            style: TextStyle(fontSize: 11.5, color: secondaryText),
                                          ),
                                          _buildDaysLeftBadge(context, daysRemaining, isThai),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                ConstrainedBox(
                                  constraints: const BoxConstraints(maxWidth: 135),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerRight,
                                    child: Text(
                                      '$amountPrefix${Money(tx.amountThbSatang).format(symbol: '฿')}',
                                      style: VaultTheme.tabular(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14.5,
                                        color: amountColor,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            _buildTrashActionRow(
                              context,
                              isThai: isThai,
                              onPermanentDelete: () async {
                                final confirm = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    title: Text(isThai ? 'ลบรายการถาวร' : 'Permanently Delete'),
                                    content: Text(
                                      isThai
                                          ? 'รายการนี้จะถูกลบถาวรและไม่สามารถกู้คืนได้อีก'
                                          : 'This transaction will be permanently deleted and cannot be recovered.',
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.of(ctx).pop(false),
                                        child: Text(isThai ? 'ยกเลิก' : 'Cancel'),
                                      ),
                                      FilledButton(
                                        style: FilledButton.styleFrom(backgroundColor: VaultTheme.negative(ctx)),
                                        onPressed: () => Navigator.of(ctx).pop(true),
                                        child: Text(isThai ? 'ลบถาวร' : 'Delete'),
                                      ),
                                    ],
                                  ),
                                );
                                if (confirm == true && mounted) {
                                  await txDao.permanentlyDeleteTransaction(tx.id);
                                  setState(() {});
                                }
                              },
                              onRestore: () async {
                                await txDao.restoreTransaction(tx.id);
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(isThai ? 'กู้คืนรายการเรียบร้อยแล้ว' : 'Transaction restored'),
                                    ),
                                  );
                                  if (mounted) setState(() {});
                                }
                              },
                            ),
                          ],
                        ),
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

  Widget _buildAccountsTab(AccountsDao accDao, bool isThai) {
    final dateFormat = DateFormat('d MMM yyyy, HH:mm', isThai ? 'th' : 'en_US');

    return FutureBuilder<List<Account>>(
      future: accDao.getDeletedAccounts(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final deletedAccounts = snapshot.data ?? [];
        if (deletedAccounts.isEmpty) {
          return _buildEmptyState(
            context,
            title: isThai ? 'ไม่มีบัญชีในถังขยะ' : 'No accounts in trash',
            subtitle: isThai
                ? 'บัญชีที่ถูกลบจะถูกเก็บไว้ที่นี่ 30 วันก่อนลบถาวร'
                : 'Deleted accounts are kept here for 30 days before permanent deletion',
          );
        }

        final now = DateTime.now();
        final isDark = VaultTheme.isDark(context);
        final primaryText = VaultTheme.primaryText(context);
        final secondaryText = VaultTheme.secondaryText(context);
        final dangerColor = VaultTheme.negative(context);
        final hairlineColor = VaultTheme.border(context).withValues(alpha: isDark ? 0.45 : 0.65);

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              itemCount: deletedAccounts.length,
              separatorBuilder: (_, _) => Divider(height: 1, thickness: 0.6, color: hairlineColor),
              itemBuilder: (context, index) {
                final acc = deletedAccounts[index];
                final deletedDate = acc.deletedAt ?? now;
                final daysRemaining = (30 - now.difference(deletedDate).inDays).clamp(0, 30);

                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: dangerColor.withValues(alpha: isDark ? 0.20 : 0.12),
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Icon(Icons.account_balance_rounded, color: dangerColor, size: 19),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  acc.name,
                                  style: TextStyle(
                                    fontFamily: VaultTheme.fontFamily,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                    color: primaryText,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  '${acc.currencyCode} · ${acc.accountType}',
                                  style: TextStyle(fontSize: 12, color: secondaryText),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          _buildDaysLeftBadge(context, daysRemaining, isThai),
                        ],
                      ),
                      const SizedBox(height: 8),
                      FutureBuilder<int>(
                        future: accDao.countTransactionsForAccount(acc.id),
                        builder: (context, txCountSnap) {
                          final count = txCountSnap.data ?? 0;
                          return Text(
                            isThai
                                ? 'ลบเมื่อ: ${dateFormat.format(deletedDate)} (มี $count รายการธุรกรรม)'
                                : 'Deleted: ${dateFormat.format(deletedDate)} ($count transactions)',
                            style: TextStyle(fontSize: 12, color: secondaryText),
                          );
                        },
                      ),
                      const SizedBox(height: 8),
                      _buildTrashActionRow(
                        context,
                        isThai: isThai,
                        onPermanentDelete: () => _confirmPermanentDelete(acc),
                        onRestore: () => _confirmRestore(acc),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _buildAssetsTab(InvestmentsDao invDao, bool isThai) {
    final dateFormat = DateFormat('d MMM yyyy, HH:mm', isThai ? 'th' : 'en_US');

    return FutureBuilder<List<Asset>>(
      future: invDao.getDeletedAssets(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final deletedAssets = snapshot.data ?? [];
        if (deletedAssets.isEmpty) {
          return _buildEmptyState(
            context,
            title: isThai ? 'ไม่มีหุ้นหรือสินทรัพย์ในถังขยะ' : 'No assets in trash',
            subtitle: isThai
                ? 'สินทรัพย์ที่ถูกลบจะถูกเก็บไว้ที่นี่ 30 วันก่อนลบถาวร'
                : 'Deleted assets are kept here for 30 days before permanent deletion',
          );
        }

        final now = DateTime.now();
        final isDark = VaultTheme.isDark(context);
        final primaryText = VaultTheme.primaryText(context);
        final secondaryText = VaultTheme.secondaryText(context);
        final assetColor = isDark ? Colors.purple.shade200 : Colors.purple.shade700;
        final hairlineColor = VaultTheme.border(context).withValues(alpha: isDark ? 0.45 : 0.65);

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              itemCount: deletedAssets.length,
              separatorBuilder: (_, _) => Divider(height: 1, thickness: 0.6, color: hairlineColor),
              itemBuilder: (context, index) {
                final asset = deletedAssets[index];
                final deletedDate = asset.deletedAt ?? now;
                final daysRemaining = (30 - now.difference(deletedDate).inDays).clamp(0, 30);

                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: assetColor.withValues(alpha: isDark ? 0.20 : 0.12),
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Icon(Icons.show_chart_rounded, color: assetColor, size: 19),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  asset.symbol,
                                  style: TextStyle(
                                    fontFamily: VaultTheme.fontFamily,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                    color: primaryText,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  '${asset.name} (${_formatAssetType(asset.assetType, isThai)})',
                                  style: TextStyle(fontSize: 12, color: secondaryText),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          _buildDaysLeftBadge(context, daysRemaining, isThai),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        isThai
                            ? 'ลบเมื่อ: ${dateFormat.format(deletedDate)} · สกุลเงิน: ${asset.currencyCode}'
                            : 'Deleted: ${dateFormat.format(deletedDate)} · Currency: ${asset.currencyCode}',
                        style: TextStyle(fontSize: 12, color: secondaryText),
                      ),
                      const SizedBox(height: 8),
                      _buildTrashActionRow(
                        context,
                        isThai: isThai,
                        onPermanentDelete: () => _confirmPermanentDeleteAsset(asset),
                        onRestore: () => _confirmRestoreAsset(asset),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}
