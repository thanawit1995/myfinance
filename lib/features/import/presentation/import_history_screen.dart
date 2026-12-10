import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/theme/vault_theme.dart';

class ImportHistoryScreen extends ConsumerStatefulWidget {
  const ImportHistoryScreen({super.key});

  @override
  ConsumerState<ImportHistoryScreen> createState() => _ImportHistoryScreenState();
}

class _ImportHistoryScreenState extends ConsumerState<ImportHistoryScreen> {
  bool _isLoading = false;

  Future<void> _rollbackBatch(String batchId, String fileName, int count) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ยืนยันยกเลิกการนำเข้า (Rollback)'),
        content: Text('คุณต้องการลบรายการทั้งหมด ($count รายการ) ที่นำเข้าจากไฟล์ "$fileName" ใช่หรือไม่?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('ยกเลิก'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: VaultTheme.negative(context)),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('ลบรายการที่นำเข้า'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _isLoading = true);
    try {
      final deletedCount = await ref.read(importBatchesDaoProvider).rollbackBatch(batchId);
      ref.read(transactionsVersionProvider.notifier).state++;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('ยกเลิกการนำเข้าเรียบร้อยแล้ว (ลบ $deletedCount รายการ)'),
            backgroundColor: VaultTheme.positive(context),
          ),
        );
        setState(() {}); // refresh
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('เกิดข้อผิดพลาดในการยกเลิก: $e'),
            backgroundColor: VaultTheme.negative(context),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final dateFormat = DateFormat('dd MMM yyyy, HH:mm', 'th');
    final isDark = VaultTheme.isDark(context);
    final bg = VaultTheme.background(context);
    final surface = VaultTheme.surface(context);
    final border = VaultTheme.border(context);
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final mutedText = VaultTheme.mutedText(context);
    final accent = VaultTheme.accent(context);
    final positive = VaultTheme.positive(context);
    final negative = VaultTheme.negative(context);
    final hairlineColor = border.withValues(alpha: isDark ? 0.45 : 0.7);

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: surface,
        foregroundColor: primaryText,
        title: Text(
          'ประวัติการนำเข้าไฟล์ CSV',
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 16.5,
            fontWeight: FontWeight.bold,
            color: primaryText,
          ),
        ),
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
            child: _isLoading
                ? Center(child: CircularProgressIndicator(color: accent))
                : FutureBuilder(
                    future: ref.read(importBatchesDaoProvider).getAllBatches(),
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return Center(child: CircularProgressIndicator(color: accent));
                      }
                      final batches = snapshot.data ?? [];
                      if (batches.isEmpty) {
                        return Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.history, size: 64, color: mutedText),
                              const SizedBox(height: 16),
                              Text(
                                'ยังไม่มีประวัติการนำเข้าไฟล์',
                                style: TextStyle(
                                  fontFamily: VaultTheme.fontFamily,
                                  color: secondaryText,
                                  fontSize: 16,
                                ),
                              ),
                            ],
                          ),
                        );
                      }

                      return ListView.separated(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        itemCount: batches.length,
                        separatorBuilder: (_, _) => Divider(height: 20, thickness: 0.65, color: hairlineColor),
                        itemBuilder: (context, index) {
                          final batch = batches[index];
                          final isRolledBack = batch.isRolledBack;
                          final badgeColor = isRolledBack ? mutedText : positive;

                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      isRolledBack ? Icons.undo : Icons.insert_drive_file_outlined,
                                      size: 20,
                                      color: isRolledBack ? mutedText : accent,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        batch.fileName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontFamily: VaultTheme.fontFamily,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                          decoration: isRolledBack ? TextDecoration.lineThrough : null,
                                          color: isRolledBack ? mutedText : primaryText,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: badgeColor.withValues(alpha: isDark ? 0.2 : 0.12),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        isRolledBack ? 'ยกเลิกแล้ว (Rolled Back)' : 'สำเร็จ',
                                        style: TextStyle(
                                          fontFamily: VaultTheme.fontFamily,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.bold,
                                          color: badgeColor,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        'รูปแบบ: ${batch.templateType}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontFamily: VaultTheme.fontFamily,
                                          fontSize: 12.5,
                                          color: secondaryText,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      'นำเข้า: ${batch.totalImported} รายการ',
                                      style: VaultTheme.tabular(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: primaryText,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  'วันที่นำเข้า: ${dateFormat.format(batch.importedAt)}',
                                  style: TextStyle(
                                    fontFamily: VaultTheme.fontFamily,
                                    fontSize: 12,
                                    color: mutedText,
                                  ),
                                ),
                                if (isRolledBack && batch.rolledBackAt != null)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(
                                      'ยกเลิกเมื่อ: ${dateFormat.format(batch.rolledBackAt!)}',
                                      style: TextStyle(
                                        fontFamily: VaultTheme.fontFamily,
                                        fontSize: 12,
                                        color: negative,
                                      ),
                                    ),
                                  ),
                                if (!isRolledBack && batch.totalImported > 0) ...[
                                  const SizedBox(height: 10),
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: negative,
                                        side: BorderSide(color: negative.withValues(alpha: 0.45)),
                                      ),
                                      icon: Icon(Icons.undo, size: 16, color: negative),
                                      label: const Text('ยกเลิกการนำเข้าชุดนี้ (Rollback 1 คลิก)'),
                                      onPressed: () => _rollbackBatch(
                                        batch.id,
                                        batch.fileName,
                                        batch.totalImported,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          );
                        },
                      );
                    },
                  ),
          ),
        ),
      ),
    );
  }
}
