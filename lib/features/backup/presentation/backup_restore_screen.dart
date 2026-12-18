import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/database/database_provider.dart';
import '../../../core/money/money.dart';
import '../../../core/services/backup_restore_service.dart';
import '../../../core/services/time_machine_diff_calculator.dart';
import '../../../core/services/time_machine_service.dart';
import '../../../core/sync/auth_service.dart';
import '../../../core/sync/sync_service.dart';
import '../../../core/theme/vault_theme.dart';

class BackupRestoreScreen extends ConsumerStatefulWidget {
  const BackupRestoreScreen({super.key});

  @override
  ConsumerState<BackupRestoreScreen> createState() => _BackupRestoreScreenState();
}

class _BackupRestoreScreenState extends ConsumerState<BackupRestoreScreen> {
  bool _isLoading = false;
  bool _isLoadingTimeline = false;
  int _currentAccountsCount = 0;
  int _currentTxCount = 0;
  int _currentDbSize = 0;
  bool _quickStartupSyncEnabled = true;
  List<TimeMachineCheckpoint> _checkpoints = const [];

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  Future<void> _loadStats() async {
    try {
      final db = ref.read(databaseProvider);
      final service = ref.read(backupRestoreServiceProvider);
      final quickSyncOn = await SyncService.isQuickStartupSyncEnabled();

      final accounts = await db.accountsDao.getActiveAccounts();
      final txRow = await db
          .customSelect('SELECT count(*) as cnt FROM transactions WHERE deleted_at IS NULL')
          .getSingleOrNull();
      final txCount = txRow?.data['cnt'] as int? ?? 0;

      int dbSize = 0;
      if (!kIsWeb) {
        final localDb = await service.getLocalDatabaseFile();
        if (localDb != null && await localDb.exists()) {
          dbSize = await localDb.length();
        }
      }

      if (mounted) {
        setState(() {
          _currentAccountsCount = accounts.length;
          _currentTxCount = txCount;
          _currentDbSize = dbSize;
          _quickStartupSyncEnabled = quickSyncOn;
        });
      }
    } catch (_) {}

    await _loadTimeMachineCheckpoints();
  }

  Future<void> _loadTimeMachineCheckpoints() async {
    if (mounted) setState(() => _isLoadingTimeline = true);
    try {
      final list = await ref.read(syncServiceProvider.notifier).listTimeMachineCheckpoints();
      if (mounted) {
        setState(() {
          _checkpoints = list;
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _isLoadingTimeline = false);
    }
  }

  Future<void> _handleOpenCheckpoint(TimeMachineCheckpoint checkpoint) async {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    setState(() => _isLoading = true);
    try {
      final report = await ref
          .read(syncServiceProvider.notifier)
          .inspectTimeMachineDiff(checkpoint);
      if (!mounted) return;
      setState(() => _isLoading = false);

      final confirmed = await _showDiffPreviewSheet(checkpoint, report, isThai);
      if (confirmed == true && mounted) {
        await _executeRestoreCheckpoint(checkpoint, isThai);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${isThai ? "ไม่สามารถตรวจสอบจุดย้อนเวลาได้: " : "Cannot inspect checkpoint: "}$e'),
          backgroundColor: VaultTheme.negative(context),
        ),
      );
    }
  }

  Future<void> _executeRestoreCheckpoint(TimeMachineCheckpoint checkpoint, bool isThai) async {
    setState(() => _isLoading = true);
    try {
      final ok = await ref
          .read(syncServiceProvider.notifier)
          .restoreTimeMachineCheckpoint(checkpoint);
      if (ok) {
        ref.read(transactionsVersionProvider.notifier).state++;
      }
      await _loadStats();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: ok ? VaultTheme.positive(context) : VaultTheme.negative(context),
          content: Text(
            ok
                ? (isThai
                    ? 'ย้อนเวลาข้อมูลเรียบร้อยแล้ว (เก็บจุดก่อนย้อนเวลาไว้ให้อัตโนมัติ)'
                    : 'Restored to selected point in time cleanly')
                : (isThai ? 'ย้อนเวลาข้อมูลไม่สำเร็จ' : 'Failed to restore checkpoint'),
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${isThai ? "เกิดข้อผิดพลาด: " : "Error: "}$e'),
          backgroundColor: VaultTheme.negative(context),
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<bool?> _showDiffPreviewSheet(
    TimeMachineCheckpoint checkpoint,
    TimeMachineDiffReport report,
    bool isThai,
  ) {
    final dateFmt = DateFormat('dd MMM yyyy, HH:mm', isThai ? 'th' : 'en_US');
    final accent = VaultTheme.accent(context);
    final isDark = VaultTheme.isDark(context);

    final restoreColor = VaultTheme.positive(context);
    final removeColor = VaultTheme.negative(context);
    final modifyColor = isDark ? const Color(0xFFFFB74D) : const Color(0xFFD97706);

    final primaryBtnFg = ThemeData.estimateBrightnessForColor(accent) == Brightness.dark
        ? Colors.white
        : Colors.black87;

    final otherDiffs = <({String label, TimeMachineTableDiff diff})>[
      if (report.accounts.hasChanges)
        (label: isThai ? 'บัญชี' : 'Accounts', diff: report.accounts),
      if (report.assets.hasChanges)
        (label: isThai ? 'สินทรัพย์' : 'Assets', diff: report.assets),
      if (report.investmentLots.hasChanges)
        (label: isThai ? 'Lot ซื้อหุ้น' : 'Buy Lots', diff: report.investmentLots),
      if (report.budgets.hasChanges)
        (label: isThai ? 'งบประมาณ' : 'Budgets', diff: report.budgets),
      if (report.liabilities.hasChanges)
        (label: isThai ? 'หนี้สิน' : 'Liabilities', diff: report.liabilities),
      if (report.insurancePolicies.hasChanges)
        (label: isThai ? 'ประกัน' : 'Insurance', diff: report.insurancePolicies),
    ];

    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final maxHeight = MediaQuery.of(ctx).size.height * 0.85;
        return SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 640, maxHeight: maxHeight),
              child: Container(
                margin: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                decoration: BoxDecoration(
                  color: VaultTheme.surface(ctx),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: VaultTheme.border(ctx).withValues(alpha: isDark ? 0.8 : 0.9),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Drag handle + Title
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Center(
                            child: Container(
                              width: 38,
                              height: 4,
                              decoration: BoxDecoration(
                                color: VaultTheme.border(ctx),
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: accent.withValues(alpha: isDark ? 0.2 : 0.12),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(Icons.history_rounded, color: accent, size: 22),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      isThai
                                          ? 'เปรียบเทียบก่อนย้อนเวลา'
                                          : 'Compare Before Restoring',
                                      style: TextStyle(
                                        fontFamily: VaultTheme.fontFamily,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                        color: VaultTheme.primaryText(ctx),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${dateFmt.format(checkpoint.createdAt)} • ${checkpoint.deviceName}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: VaultTheme.secondaryText(ctx),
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
                    Divider(height: 1, color: VaultTheme.border(ctx)),

                    // Scrollable diff summary
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (!report.hasAnyChange) ...[
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: VaultTheme.background(ctx),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: VaultTheme.border(ctx)),
                                ),
                                child: Row(
                                  children: [
                                    Icon(Icons.check_circle_outline_rounded, color: restoreColor, size: 20),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        isThai
                                            ? 'ข้อมูลในจุดเวลานี้เหมือนกับปัจจุบันทุกประการ'
                                            : 'This snapshot matches your current data identically.',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: VaultTheme.primaryText(ctx),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ] else ...[
                              Text(
                                isThai
                                    ? 'สรุปการเปลี่ยนแปลงในรายการธุรกรรม'
                                    : 'Transaction Changes Summary',
                                style: TextStyle(
                                  fontFamily: VaultTheme.fontFamily,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: VaultTheme.primaryText(ctx),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: _buildDiffCountBadge(
                                      ctx,
                                      color: restoreColor,
                                      count: report.transactions.willRestoreCount,
                                      prefix: '+',
                                      label: isThai ? 'จะนำกลับมา' : 'Restore',
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: _buildDiffCountBadge(
                                      ctx,
                                      color: removeColor,
                                      count: report.transactions.willRemoveCount,
                                      prefix: '-',
                                      label: isThai ? 'จะหายไป' : 'Remove',
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: _buildDiffCountBadge(
                                      ctx,
                                      color: modifyColor,
                                      count: report.transactions.willModifyCount,
                                      prefix: '~',
                                      label: isThai ? 'ย้อนค่าเดิม' : 'Revert',
                                    ),
                                  ),
                                ],
                              ),

                              if (otherDiffs.isNotEmpty) ...[
                                const SizedBox(height: 14),
                                Text(
                                  isThai ? 'หมวดข้อมูลอื่นที่เปลี่ยนแปลง' : 'Other Affected Data',
                                  style: TextStyle(
                                    fontFamily: VaultTheme.fontFamily,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: VaultTheme.secondaryText(ctx),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: otherDiffs.map((entry) {
                                    return Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                      decoration: BoxDecoration(
                                        color: VaultTheme.background(ctx),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(color: VaultTheme.border(ctx)),
                                      ),
                                      child: Text(
                                        '${entry.label}: ${entry.diff.totalChanges} ${isThai ? "รายการ" : "items"}',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: VaultTheme.primaryText(ctx),
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ],

                              if (report.sampleChanges.isNotEmpty) ...[
                                const SizedBox(height: 16),
                                Text(
                                  isThai
                                      ? 'ตัวอย่างรายการที่เปลี่ยนแปลง (สูงสุด ${TimeMachineDiffCalculator.maxSampleChanges} รายการ)'
                                      : 'Sample Changed Items (up to ${TimeMachineDiffCalculator.maxSampleChanges})',
                                  style: TextStyle(
                                    fontFamily: VaultTheme.fontFamily,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: VaultTheme.secondaryText(ctx),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                ...report.sampleChanges.map((item) {
                                  final Color badgeColor;
                                  final String badgeText;
                                  switch (item.kind) {
                                    case TimeMachineChangeKind.added:
                                      badgeColor = restoreColor;
                                      badgeText = isThai ? 'นำกลับมา' : 'Restore';
                                      break;
                                    case TimeMachineChangeKind.removed:
                                      badgeColor = removeColor;
                                      badgeText = isThai ? 'จะหายไป' : 'Remove';
                                      break;
                                    case TimeMachineChangeKind.modified:
                                      badgeColor = modifyColor;
                                      badgeText = isThai ? 'ย้อนค่าเดิม' : 'Revert';
                                      break;
                                  }

                                  final amountText = _formatSampleAmount(item);
                                  final dateStr = item.date != null
                                      ? DateFormat('dd MMM yyyy', isThai ? 'th' : 'en_US').format(item.date!)
                                      : '';

                                  return Container(
                                    margin: const EdgeInsets.only(bottom: 8),
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                    decoration: BoxDecoration(
                                      color: VaultTheme.background(ctx),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: VaultTheme.border(ctx).withValues(alpha: 0.7),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: badgeColor.withValues(alpha: isDark ? 0.24 : 0.14),
                                            borderRadius: BorderRadius.circular(8),
                                          ),
                                          child: Text(
                                            badgeText,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: badgeColor,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                item.title,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w600,
                                                  color: VaultTheme.primaryText(ctx),
                                                ),
                                              ),
                                              if (dateStr.isNotEmpty || (item.detail ?? '').isNotEmpty)
                                                Text(
                                                  [
                                                    if (dateStr.isNotEmpty) dateStr,
                                                    if ((item.detail ?? '').isNotEmpty) item.detail!,
                                                  ].join(' • '),
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    color: VaultTheme.secondaryText(ctx),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                        if (amountText.isNotEmpty) ...[
                                          const SizedBox(width: 8),
                                          Text(
                                            amountText,
                                            style: VaultTheme.tabular(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w700,
                                              color: VaultTheme.primaryText(ctx),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  );
                                }),
                              ],
                            ],

                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: isDark ? 0.14 : 0.08),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.shield_outlined, size: 16, color: accent),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      isThai
                                          ? 'ปลอดภัย: ระบบจะบันทึกข้อมูลปัจจุบันเป็นจุด "ก่อนย้อนเวลา" ไว้ให้อัตโนมัติก่อนกู้คืน'
                                          : 'Safe: Your current state is automatically saved as a pre-restore checkpoint.',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        height: 1.35,
                                        color: VaultTheme.primaryText(ctx),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    // Action buttons
                    Divider(height: 1, color: VaultTheme.border(ctx)),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                      child: Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: VaultTheme.primaryText(ctx),
                                side: BorderSide(color: VaultTheme.border(ctx)),
                                minimumSize: const Size(0, 46),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              onPressed: () => Navigator.of(ctx).pop(false),
                              child: Text(
                                isThai ? 'ยกเลิก' : 'Cancel',
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: accent,
                                foregroundColor: primaryBtnFg,
                                minimumSize: const Size(0, 46),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              icon: const Icon(Icons.restore_rounded, size: 19),
                              label: Text(
                                isThai ? 'ย้อนกลับไปเวลานี้' : 'Restore to This Time',
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                              onPressed: () => Navigator.of(ctx).pop(true),
                            ),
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
      },
    );
  }

  String _formatSampleAmount(TimeMachineSampleChange item) {
    if (item.kind == TimeMachineChangeKind.modified &&
        item.currentAmountSatang != null &&
        item.targetAmountSatang != null &&
        item.currentAmountSatang != item.targetAmountSatang) {
      final cur = Money(item.currentAmountSatang!).format(symbol: '฿');
      final tgt = Money(item.targetAmountSatang!).format(symbol: '฿');
      return '$cur → $tgt';
    }
    final satang = item.targetAmountSatang ?? item.currentAmountSatang;
    if (satang == null || satang == 0) return '';
    return Money(satang).format(symbol: '฿');
  }

  Widget _buildDiffCountBadge(
    BuildContext context, {
    required Color color,
    required int count,
    required String prefix,
    required String label,
  }) {
    final isDark = VaultTheme.isDark(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.18 : 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: isDark ? 0.4 : 0.28)),
      ),
      child: Column(
        children: [
          Text(
            count > 0 ? '$prefix$count' : '0',
            maxLines: 1,
            style: VaultTheme.tabular(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: VaultTheme.primaryText(context),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(currentUserProvider, (previous, next) {
      final isThaiNow = Localizations.localeOf(context).languageCode == 'th';
      if (previous?.id != next?.id) {
        _loadTimeMachineCheckpoints();
      }
      if (previous == null && next != null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: VaultTheme.positive(context),
              content: Text(
                isThaiNow
                    ? 'เข้าสู่ระบบด้วย Google สำเร็จ (${next.email ?? "Google Account"})'
                    : 'Signed in with Google successfully (${next.email ?? "Google Account"})',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
              ),
            ),
          );
        }
      }
    });

    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final user = ref.watch(currentUserProvider);
    final syncState = ref.watch(syncServiceProvider);

    return Scaffold(
      backgroundColor: VaultTheme.background(context),
      appBar: AppBar(
        backgroundColor: VaultTheme.surface(context),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: Text(
          isThai ? 'ซิงค์และสำรองข้อมูล' : 'Sync & Backup',
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: VaultTheme.primaryText(context),
          ),
        ),
      ),
      body: SafeArea(
        child: _isLoading
            ? Center(child: CircularProgressIndicator(color: VaultTheme.accent(context)))
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                    children: [
                      // 1. Auto Cloud Sync Hero Card
                      _buildCloudSyncHeroCard(context, isThai, user, syncState),
                      const SizedBox(height: 16),

                      // 2. Time Machine Card (100% Automatic Emergency Rollback)
                      _buildTimeMachineCard(context, isThai),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _sectionCard(BuildContext context, {required Widget child}) {
    final isDark = VaultTheme.isDark(context);
    return Container(
      decoration: BoxDecoration(
        color: VaultTheme.surface(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: VaultTheme.border(context).withValues(alpha: isDark ? 0.65 : 0.85),
          width: 1,
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      padding: const EdgeInsets.all(18),
      child: child,
    );
  }

  Widget _buildCloudSyncHeroCard(
    BuildContext context,
    bool isThai,
    dynamic user,
    SyncState syncState,
  ) {
    final isLoggedIn = user != null;
    final isDark = VaultTheme.isDark(context);
    final accent = VaultTheme.accent(context);
    final primaryBtnFg = ThemeData.estimateBrightnessForColor(accent) == Brightness.dark
        ? Colors.white
        : Colors.black87;
    final sizeKb = (_currentDbSize / 1024).toStringAsFixed(1);
    final dateFormat = DateFormat('dd MMM yyyy, HH:mm', isThai ? 'th' : 'en_US');

    final Color statusColor;
    final String statusLabel;
    final String badgeLabel;
    final IconData statusIcon;

    if (!isLoggedIn) {
      statusColor = VaultTheme.mutedText(context);
      statusLabel = isThai ? 'ยังไม่เชื่อมต่อบัญชีคลาวด์' : 'Not connected';
      badgeLabel = isThai ? 'ออฟไลน์' : 'OFFLINE';
      statusIcon = Icons.cloud_off_rounded;
    } else {
      switch (syncState.status) {
        case SyncStatus.syncing:
          statusColor = VaultTheme.accent(context);
          statusLabel = isThai ? 'กำลังซิงค์ข้อมูลกับคลาวด์...' : 'Syncing with cloud...';
          badgeLabel = isThai ? 'กำลังซิงค์' : 'SYNCING';
          statusIcon = Icons.sync_rounded;
          break;
        case SyncStatus.offline:
          statusColor = isDark ? const Color(0xFFFFB74D) : const Color(0xFFE65100);
          statusLabel = isThai ? 'ไม่มีอินเทอร์เน็ต (ซิงค์เมื่อต่อเน็ต)' : 'Offline (waiting for network)';
          badgeLabel = isThai ? 'ออฟไลน์' : 'OFFLINE';
          statusIcon = Icons.wifi_off_rounded;
          break;
        case SyncStatus.error:
          statusColor = VaultTheme.negative(context);
          statusLabel = isThai ? 'ซิงค์ล่าสุดพบข้อผิดพลาด' : 'Last sync encountered an error';
          badgeLabel = isThai ? 'มีข้อผิดพลาด' : 'ERROR';
          statusIcon = Icons.error_outline_rounded;
          break;
        case SyncStatus.idle:
          statusColor = VaultTheme.positive(context);
          statusLabel = isThai ? 'ซิงค์อัตโนมัติทำงานปกติ' : 'Auto-Sync active';
          badgeLabel = isThai ? 'พร้อมใช้งาน' : 'ACTIVE';
          statusIcon = Icons.cloud_done_rounded;
          break;
      }
    }

    return _sectionCard(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: isDark ? 0.18 : 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: syncState.status == SyncStatus.syncing
                    ? Center(
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2.2, color: statusColor),
                        ),
                      )
                    : Icon(statusIcon, size: 22, color: statusColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            isThai ? 'ซิงค์คลาวด์อัตโนมัติ' : 'Auto Cloud Sync',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                              color: VaultTheme.primaryText(context),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: isDark ? 0.22 : 0.14),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            badgeLabel,
                            style: TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: statusColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      isLoggedIn
                          ? (user.email ?? statusLabel)
                          : (isThai
                              ? 'เชื่อมต่อเพื่อซิงค์ข้อมูลอัตโนมัติระหว่าง PC, มือถือ และ Web'
                              : 'Connect to sync automatically across PC, Mobile & Web'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 12.5,
                        color: VaultTheme.secondaryText(context),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),

          // Metadata Box
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: VaultTheme.background(context),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: VaultTheme.border(context).withValues(alpha: 0.6)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      isThai ? 'สถานะ' : 'Status',
                      style: TextStyle(fontSize: 12, color: VaultTheme.secondaryText(context)),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        statusLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: statusColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      isThai ? 'ซิงค์ล่าสุด' : 'Last Synced',
                      style: TextStyle(fontSize: 12, color: VaultTheme.secondaryText(context)),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        syncState.lastSyncAt != null
                            ? dateFormat.format(syncState.lastSyncAt!)
                            : (isThai ? 'ยังไม่เคยซิงค์' : 'Never'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: VaultTheme.primaryText(context),
                        ),
                      ),
                    ),
                  ],
                ),
                if (syncState.errorMessage != null) ...[
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.warning_amber_rounded, size: 15, color: VaultTheme.negative(context)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          syncState.errorMessage!,
                          style: TextStyle(fontSize: 11.5, color: VaultTheme.negative(context)),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 14),

          // Integrated 3-column local stats strip
          Row(
            children: [
              Expanded(
                child: _buildStatCell(
                  context,
                  label: isThai ? 'บัญชี' : 'Accounts',
                  value: '$_currentAccountsCount ${isThai ? 'บัญชี' : 'accs'}',
                ),
              ),
              Container(height: 28, width: 1, color: VaultTheme.border(context)),
              Expanded(
                child: _buildStatCell(
                  context,
                  label: isThai ? 'รายการธุรกรรม' : 'Transactions',
                  value: '$_currentTxCount ${isThai ? 'รายการ' : 'items'}',
                ),
              ),
              Container(height: 28, width: 1, color: VaultTheme.border(context)),
              Expanded(
                child: _buildStatCell(
                  context,
                  label: isThai ? (kIsWeb ? 'แหล่งเก็บ' : 'ขนาดไฟล์') : (kIsWeb ? 'Storage' : 'Size'),
                  value: kIsWeb ? (isThai ? 'เบราว์เซอร์' : 'Browser') : '$sizeKb KB',
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          if (isLoggedIn) ...[
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: primaryBtnFg,
                  minimumSize: const Size(0, 46),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _isLoading || syncState.status == SyncStatus.syncing
                    ? null
                    : () async {
                        final res = await ref
                            .read(syncServiceProvider.notifier)
                            .reconcileAndSyncAll(silent: false);
                        if (!mounted) return;
                        await _loadStats();
                        if (!mounted || !context.mounted) return;
                        final latestState = ref.read(syncServiceProvider);
                        if (latestState.status == SyncStatus.error && latestState.errorMessage != null) {
                          return;
                        }
                        final hasDiff = res.pushed > 0 || res.pulled > 0 || res.repaired > 0;
                        final msg = hasDiff
                            ? (isThai
                                ? 'ซิงค์ข้อมูลครบถ้วนแล้ว (ส่งขึ้นคลาวด์ ${res.pushed} · ดึงลงเครื่อง ${res.pulled} รายการ)'
                                : 'Full sync complete (pushed ${res.pushed}, pulled ${res.pulled})')
                            : (isThai
                                ? 'ตรวจสอบแล้ว ข้อมูลตรงกับคลาวด์ครบถ้วน'
                                : 'Verified: all data is up to date with cloud');
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            backgroundColor: VaultTheme.positive(context),
                            content: Text(
                              msg,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                            ),
                          ),
                        );
                      },
                icon: const Icon(Icons.sync_rounded, size: 20),
                label: Text(
                  isThai ? 'ซิงค์ตอนนี้' : 'Sync Now',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: VaultTheme.background(context),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: VaultTheme.border(context).withValues(alpha: 0.6)),
              ),
              child: Row(
                children: [
                  Icon(Icons.flash_on_rounded, size: 19, color: accent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isThai ? 'ซิงค์อัตโนมัติเมื่อเปิดแอป' : 'Auto-Sync on App Launch',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: VaultTheme.primaryText(context),
                          ),
                        ),
                        Text(
                          isThai
                              ? 'ซิงค์ข้อมูลล่าสุดอัตโนมัติทุกครั้งที่เปิดหรือต่อเน็ต'
                              : 'Automatically syncs delta updates on open or reconnect',
                          style: TextStyle(fontSize: 11, color: VaultTheme.secondaryText(context)),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: _quickStartupSyncEnabled,
                    activeThumbColor: accent,
                    onChanged: (val) async {
                      setState(() => _quickStartupSyncEnabled = val);
                      await SyncService.setQuickStartupSyncEnabled(val);
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: VaultTheme.negative(context),
                  side: BorderSide(color: VaultTheme.negative(context).withValues(alpha: 0.45)),
                  minimumSize: const Size(0, 44),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                icon: const Icon(Icons.logout_rounded, size: 18),
                label: Text(
                  isThai ? 'ออกจากระบบคลาวด์' : 'Sign Out from Cloud',
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
                onPressed: _isLoading ? null : () => _confirmSignOut(context, isThai),
              ),
            ),
          ] else ...[
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: isDark ? Colors.white : VaultTheme.primaryText(context),
                  foregroundColor: isDark ? Colors.black87 : Colors.white,
                  minimumSize: const Size(0, 46),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                icon: Image.asset(
                  'assets/images/google_logo.png',
                  width: 18,
                  height: 18,
                  errorBuilder: (_, _, _) => const Icon(Icons.login_rounded, size: 18),
                ),
                label: Text(
                  isThai ? 'เข้าสู่ระบบด้วย Google เพื่อเริ่มซิงค์' : 'Sign In with Google to Sync',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
                onPressed: () async {
                  try {
                    await ref.read(authServiceProvider).signInWithGoogle();
                  } catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Error: $e'), backgroundColor: VaultTheme.negative(context)),
                      );
                    }
                  }
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTimeMachineCard(BuildContext context, bool isThai) {
    final accent = VaultTheme.accent(context);
    final isDark = VaultTheme.isDark(context);
    final dateFmt = DateFormat('dd MMM yyyy • HH:mm', isThai ? 'th' : 'en_US');

    return _sectionCard(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isDark ? 0.16 : 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.history_toggle_off_rounded, size: 22, color: accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isThai ? 'Time Machine (ย้อนเวลาข้อมูลฉุกเฉิน)' : 'Time Machine (Emergency Restore)',
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: VaultTheme.primaryText(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isThai
                          ? 'ระบบเก็บประวัติอัตโนมัติสูงสุด 10 จุดล่าสุด แตะเพื่อดูความแตกต่างและย้อนเวลาได้ทันที'
                          : 'Auto-saved up to 10 snapshots. Tap any timestamp to preview changes & restore.',
                      style: TextStyle(fontSize: 12, height: 1.35, color: VaultTheme.secondaryText(context)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_isLoadingTimeline)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.2, color: accent),
                ),
              ),
            )
          else if (_checkpoints.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: VaultTheme.background(context),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: VaultTheme.border(context).withValues(alpha: 0.7)),
              ),
              child: Row(
                children: [
                  Icon(Icons.schedule_rounded, size: 19, color: VaultTheme.secondaryText(context)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      isThai
                          ? 'ยังไม่มีจุดย้อนเวลา ระบบจะบันทึกจุดแรกให้อัตโนมัติหลังซิงก์ข้อมูลสำเร็จ'
                          : 'No snapshots yet. The first checkpoint is created automatically after sync.',
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.35,
                        color: VaultTheme.secondaryText(context),
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            Column(
              children: List.generate(_checkpoints.length, (idx) {
                final cp = _checkpoints[idx];
                final isLatest = idx == 0;
                final sizeKb = (cp.sizeBytes / 1024).toStringAsFixed(0);
                final isPreRestore = cp.label == 'ก่อนย้อนเวลา';

                return Padding(
                  padding: EdgeInsets.only(top: idx == 0 ? 0 : 8),
                  child: Material(
                    color: VaultTheme.background(context),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(
                        color: isLatest
                            ? accent.withValues(alpha: 0.55)
                            : VaultTheme.border(context).withValues(alpha: 0.8),
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: _isLoading ? null : () => _handleOpenCheckpoint(cp),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        child: Row(
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: (isPreRestore
                                        ? (isDark ? const Color(0xFFFFB74D) : const Color(0xFFD97706))
                                        : accent)
                                    .withValues(alpha: isDark ? 0.2 : 0.12),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                isPreRestore
                                    ? Icons.shield_outlined
                                    : (isLatest ? Icons.star_rounded : Icons.history_rounded),
                                size: 18,
                                color: isPreRestore
                                    ? (isDark ? const Color(0xFFFFB74D) : const Color(0xFFD97706))
                                    : accent,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          dateFmt.format(cp.createdAt),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: VaultTheme.fontFamily,
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700,
                                            color: VaultTheme.primaryText(context),
                                          ),
                                        ),
                                      ),
                                      if (isPreRestore) ...[
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: (isDark
                                                    ? const Color(0xFFFFB74D)
                                                    : const Color(0xFFD97706))
                                                .withValues(alpha: 0.16),
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            isThai ? 'ก่อนย้อนเวลา' : 'Pre-Restore',
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w700,
                                              color: isDark
                                                  ? const Color(0xFFFFB74D)
                                                  : const Color(0xFFD97706),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${cp.deviceName} • ${cp.txCount} ${isThai ? "รายการ" : "tx"}${cp.sizeBytes > 0 ? " • $sizeKb KB" : ""}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: VaultTheme.secondaryText(context),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              isThai ? 'ดูความต่าง' : 'Compare',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: accent,
                              ),
                            ),
                            const SizedBox(width: 2),
                            Icon(Icons.chevron_right_rounded, size: 18, color: accent),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
        ],
      ),
    );
  }

  Widget _buildStatCell(BuildContext context, {required String label, required String value}) {
    return Column(
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 11.5, color: VaultTheme.secondaryText(context)),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: VaultTheme.tabular(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: VaultTheme.primaryText(context),
          ),
        ),
      ],
    );
  }

  Future<void> _confirmSignOut(BuildContext context, bool isThai) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.logout_rounded, color: VaultTheme.negative(context)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                isThai ? 'ยืนยันออกจากระบบ' : 'Confirm Sign Out',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        content: Text(
          isThai
              ? 'คุณต้องการออกจากระบบคลาวด์ใช่หรือไม่? (ข้อมูลในเครื่องจะไม่หาย แต่จะไม่ซิงค์กับอุปกรณ์อื่นจนกว่าจะเข้าสู่ระบบใหม่)'
              : 'Are you sure you want to sign out? (Local data will remain, but won\'t sync until you sign in again.)',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(isThai ? 'ยกเลิก' : 'Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: VaultTheme.negative(context),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(isThai ? 'ออกจากระบบ' : 'Sign Out'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await ref.read(authServiceProvider).signOut();
    }
  }
}
