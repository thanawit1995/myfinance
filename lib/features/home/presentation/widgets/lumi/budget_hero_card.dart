import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../../core/money/money.dart';
import '../../../../../core/theme/vault_theme.dart';
import '../../../../../core/widgets/budget_progress_bar.dart';
import '../../../../../l10n/app_localizations.dart';
import 'lumi_mascot_avatar.dart';

class BudgetHeroCard extends ConsumerWidget {
  final int remainingSatang;
  final int totalBudgetSatang;
  final int totalExpenseSatang;
  final int excludedExpenseSatang;
  final VoidCallback onTap;

  const BudgetHeroCard({
    super.key,
    required this.remainingSatang,
    required this.totalBudgetSatang,
    required this.totalExpenseSatang,
    this.excludedExpenseSatang = 0,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final hasBudget = totalBudgetSatang > 0;

    final percentRemaining = hasBudget
        ? ((remainingSatang / totalBudgetSatang) * 100).clamp(0, 100).toInt()
        : 100;

    final isOverBudget = hasBudget && (remainingSatang < 0 || totalExpenseSatang > totalBudgetSatang);
    final isWarning = hasBudget && !isOverBudget && percentRemaining <= 20;

    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final String defaultMascotAsset;
    if (isOverBudget) {
      defaultMascotAsset = isDark
          ? 'assets/images/lumi_mascot_shock_dark.png'
          : 'assets/images/lumi_mascot_shock.png';
    } else if (isWarning) {
      defaultMascotAsset = isDark
          ? 'assets/images/lumi_mascot_warning_dark.png'
          : 'assets/images/lumi_mascot_warning.png';
    } else {
      defaultMascotAsset = isDark
          ? 'assets/images/lumi_mascot_smile_dark.png'
          : 'assets/images/lumi_mascot_smile.png';
    }

    final customBgData = ref.watch(customCardBgProvider);
    final hasCustomBg = customBgData != null && customBgData.isNotEmpty;

    return Semantics(
      button: true,
      label: isThai ? 'งบประมาณคงเหลือ' : 'Remaining Budget',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            boxShadow: [
              BoxShadow(
                color: isDark ? Colors.black.withValues(alpha: 0.14) : const Color(0x0AFF5B9A),
                blurRadius: 10,
                offset: const Offset(0, 2),
              ),
            ],
            gradient: !hasCustomBg
                ? LinearGradient(
                    colors: isDark
                        ? const [Color(0xFF261925), Color(0xFF1E1424)]
                        : const [Color(0xFFFFF7F2), Color(0xFFFFECEF)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  )
                : null,
            image: hasCustomBg
                ? DecorationImage(
                    image: MemoryImage(
                      base64Decode(customBgData.contains(',') ? customBgData.split(',').last : customBgData),
                    ),
                    fit: BoxFit.cover,
                    colorFilter: ColorFilter.mode(
                      isDark
                          ? const Color(0xFF1A121E).withValues(alpha: 0.85)
                          : const Color(0xFFFFF7F2).withValues(alpha: 0.82),
                      BlendMode.srcOver,
                    ),
                  )
                : null,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Layer 1: Mascot sitting on the right, layered cleanly above Fix Cost row when present
                Positioned(
                  right: -2,
                  bottom: excludedExpenseSatang > 0 ? 34 : -4,
                  child: IgnorePointer(
                    child: Builder(
                      builder: (context) {
                        final mascotW = excludedExpenseSatang > 0 ? 136.0 : 148.0;
                        final mascotH = excludedExpenseSatang > 0 ? 140.0 : 154.0;
                        final customData = ref.watch(customMascotProvider);
                        if (customData != null && customData.isNotEmpty) {
                          try {
                            final commaIdx = customData.indexOf(',');
                            final b64 = commaIdx != -1 ? customData.substring(commaIdx + 1) : customData;
                            final bytes = base64Decode(b64);
                            return ClipRRect(
                              borderRadius: BorderRadius.circular(18),
                              child: Image.memory(
                                bytes,
                                width: mascotW,
                                height: mascotH,
                                fit: BoxFit.contain,
                                errorBuilder: (_, _, _) => Image.asset(
                                  defaultMascotAsset,
                                  width: mascotW,
                                  height: mascotH,
                                  fit: BoxFit.contain,
                                ),
                              ),
                            );
                          } catch (_) {}
                        }
                        return Image.asset(
                          defaultMascotAsset,
                          width: mascotW,
                          height: mascotH,
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        );
                      },
                    ),
                  ),
                ),

                // Layer 2: Main Card Content in foreground
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Card Header badge
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.08)
                                : Colors.white.withValues(alpha: 0.85),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text('✨', style: TextStyle(fontSize: 11.5)),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  l10n?.availableToSpendLumi ?? 'เงินที่ใช้ได้ในเดือนนี้',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: VaultTheme.fontFamily,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: isDark ? const Color(0xFFD3C5D0) : const Color(0xFF87767F),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 8),

                        if (!hasBudget) ...[
                          // No Budget State: friendly prompt to set a budget
                          Text(
                            l10n?.noBudgetSet ?? 'ยังไม่ได้ตั้งงบประมาณเดือนนี้',
                            style: TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: VaultTheme.primaryText(context),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              _buildSubMetric(
                                context: context,
                                label: l10n?.usedSoFar ?? 'ใช้ไปแล้ว',
                                value: Money(totalExpenseSatang).format(symbol: '฿'),
                                color: const Color(0xFFFF5B9A),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          ElevatedButton.icon(
                            onPressed: onTap,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFFF5C9D),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            ),
                            icon: const Icon(Icons.add_rounded, size: 18),
                            label: Text(
                              l10n?.setBudgetAction ?? '+ ตั้งงบประมาณ',
                              style: const TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ] else ...[
                          // Has Budget State: Big remaining budget number
                          FittedBox(
                            alignment: Alignment.centerLeft,
                            fit: BoxFit.scaleDown,
                            child: Text(
                              Money(remainingSatang).format(symbol: '฿'),
                              style: VaultTheme.tabular(
                                fontSize: 28,
                                fontWeight: FontWeight.w900,
                                color: (isOverBudget || isWarning)
                                    ? (isDark ? const Color(0xFFFF7D8D) : const Color(0xFFD32F2F))
                                    : (isDark ? Colors.white : const Color(0xFF332B32)),
                                letterSpacing: -0.5,
                              ),
                            ),
                          ),

                          const SizedBox(height: 4),

                          // Metric: Total Budget (simplified)
                          _buildSubMetric(
                            context: context,
                            label: l10n?.fromTotalBudget ?? 'จากงบรวม',
                            value: Money(totalBudgetSatang).format(symbol: '฿'),
                            color: isDark ? const Color(0xFFA594A1) : const Color(0xFF87767F),
                          ),
                        ],

                        if (hasBudget) ...[
                          const SizedBox(height: 10),
                          Text(
                            l10n?.spendingProgress ?? 'ความคืบหน้าการใช้เงิน',
                            style: TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: isDark ? const Color(0xFFD8C7D2) : const Color(0xFF87767F),
                            ),
                          ),
                          const SizedBox(height: 6),
                          BudgetProgressBar(
                            spentSatang: totalExpenseSatang,
                            limitSatang: totalBudgetSatang,
                            height: isDark ? 10.0 : 9.0,
                            opaqueBadge: true,
                          ),
                        ],
                        if (excludedExpenseSatang > 0) ...[
                          const SizedBox(height: 8),
                          Container(
                            key: const Key('lumi_hero_excluded_pill'),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF1F1623).withValues(alpha: 0.92)
                                  : Colors.white.withValues(alpha: 0.92),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.14)
                                    : const Color(0xFFE6C8D4),
                                width: 0.75,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.filter_alt_off_outlined,
                                  size: 13,
                                  color: isDark ? const Color(0xFFF3E6EF) : const Color(0xFF5B3B49),
                                ),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    l10n?.budgetExcludedSummary(
                                            Money(excludedExpenseSatang).format(symbol: '฿')) ??
                                        (isThai
                                            ? 'ไม่รวมรายการคงที่/โครงการ ${Money(excludedExpenseSatang).format(symbol: '฿')}'
                                            : 'Excl. fixed/projects ${Money(excludedExpenseSatang).format(symbol: '฿')}'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: VaultTheme.fontFamily,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: isDark ? const Color(0xFFF3E6EF) : const Color(0xFF5B3B49),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
  }

  Widget _buildSubMetric({
    required BuildContext context,
    required String label,
    required String value,
    required Color color,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: isDark ? const Color(0xFFA594A1) : const Color(0xFF87767F),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: VaultTheme.tabular(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }
}
