import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/app_database.dart';
import '../database/database_provider.dart';
import '../theme/vault_theme.dart';
import '../../l10n/app_localizations.dart';
import '../../features/budget/data/special_project_mode_provider.dart';
import '../../features/transactions/presentation/quick_add_screen.dart';
import '../../features/investments/presentation/buy_sell_trade_dialog.dart';

/// Vault Add Bottom Sheet
/// Minimal, quiet luxury modal sheet with 4 options + active Special Project Mode banner
class VaultAddSheet extends ConsumerWidget {
  final VoidCallback? onNavigateToTransactions;

  const VaultAddSheet({super.key, this.onNavigateToTransactions});

  static Future<void> show(BuildContext context, {VoidCallback? onNavigateToTransactions}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: VaultTheme.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => VaultAddSheet(onNavigateToTransactions: onNavigateToTransactions),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final borderCol = VaultTheme.border(context);
    final primaryTxt = VaultTheme.primaryText(context);
    final accentCol = VaultTheme.accent(context);
    final spState = ref.watch(specialProjectModeProvider);
    final isDark = VaultTheme.isDark(context);
    final isThai = Localizations.localeOf(context).languageCode == 'th';

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Drag handle
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: VaultTheme.mutedText(context).withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              l10n?.add ?? 'Add',
              style: TextStyle(
                fontFamily: VaultTheme.fontFamily,
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: primaryTxt,
                letterSpacing: 0.5,
              ),
              textAlign: TextAlign.center,
            ),
            if (spState.isEnabled && spState.activeProjectId != null) ...[
              const SizedBox(height: 12),
              FutureBuilder<Project?>(
                future: ref.read(projectsDaoProvider).getProjectById(spState.activeProjectId!),
                builder: (ctx, snap) {
                  final project = snap.data;
                  if (project == null) return const SizedBox.shrink();
                  final modeBg = isDark ? const Color(0xFF332615) : const Color(0xFFFFF8E6);
                  final modeAccent = isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: modeBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: const Color(0xFFF59E0B).withValues(alpha: 0.55),
                        width: 0.9,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.folder_special_rounded, size: 18, color: modeAccent),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${l10n?.specialProjectModeTitle ?? (isThai ? 'โหมดโครงการพิเศษ' : 'Special Project Mode')}: ${project.name}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: primaryTxt,
                            ),
                          ),
                        ),
                        TextButton(
                          style: TextButton.styleFrom(
                            foregroundColor: modeAccent,
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            minimumSize: const Size(0, 28),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () => ref.read(specialProjectModeProvider.notifier).disable(),
                          child: Text(
                            l10n?.specialProjectModeOffAction ?? (isThai ? 'ปิดโหมด' : 'Turn Off'),
                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
            const SizedBox(height: 16),
            Divider(color: borderCol, height: 1),
            const SizedBox(height: 8),

            // 1. Expense
            _buildOptionTile(
              context: context,
              icon: Icons.arrow_upward_rounded,
              iconColor: VaultTheme.negative(context),
              title: l10n?.expense ?? 'Expense',
              subtitle: isThai ? 'บันทึกค่าใช้จ่ายประจำวัน' : 'Record daily expense',
              onTap: () async {
                Navigator.pop(context);
                final saved = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => QuickAddScreen(
                      initialType: 'expense',
                      isModal: true,
                      onTransactionSaved: onNavigateToTransactions,
                    ),
                  ),
                );
                if (saved == true) {
                  onNavigateToTransactions?.call();
                }
              },
            ),

            // 2. Income
            _buildOptionTile(
              context: context,
              icon: Icons.arrow_downward_rounded,
              iconColor: VaultTheme.positive(context),
              title: l10n?.income ?? 'Income',
              subtitle: isThai ? 'บันทึกเงินเดือน หรือรายรับอื่น' : 'Record salary or other income',
              onTap: () async {
                Navigator.pop(context);
                final saved = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => QuickAddScreen(
                      initialType: 'income',
                      isModal: true,
                      onTransactionSaved: onNavigateToTransactions,
                    ),
                  ),
                );
                if (saved == true) {
                  onNavigateToTransactions?.call();
                }
              },
            ),

            // 3. Transfer
            _buildOptionTile(
              context: context,
              icon: Icons.swap_horiz_rounded,
              iconColor: accentCol,
              title: l10n?.transfer ?? 'Transfer',
              subtitle: isThai ? 'โอนเงินระหว่างบัญชี หรือแลกเปลี่ยน USD' : 'Transfer between accounts or USD FX',
              onTap: () async {
                Navigator.pop(context);
                final saved = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => QuickAddScreen(
                      initialType: 'transfer',
                      isModal: true,
                      onTransactionSaved: onNavigateToTransactions,
                    ),
                  ),
                );
                if (saved == true) {
                  onNavigateToTransactions?.call();
                }
              },
            ),

            // 4. Trade
            _buildOptionTile(
              context: context,
              icon: Icons.candlestick_chart_outlined,
              iconColor: accentCol,
              title: l10n?.trade ?? 'Trade',
              subtitle: isThai ? 'บันทึกการซื้อขายหุ้น, คริปโต หรือทองคำ' : 'Record stock, crypto, or gold trades',
              onTap: () {
                Navigator.pop(context);
                BuySellTradeDialog.show(context);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOptionTile({
    required BuildContext context,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: iconColor.withValues(alpha: 0.25), width: 0.75),
              ),
              child: Icon(icon, color: iconColor, size: 22),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: VaultTheme.primaryText(context),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 12,
                      color: VaultTheme.secondaryText(context),
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right,
              size: 20,
              color: VaultTheme.mutedText(context),
            ),
          ],
        ),
      ),
    );
  }
}
