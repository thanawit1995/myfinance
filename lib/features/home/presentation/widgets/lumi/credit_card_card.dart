import 'package:flutter/material.dart';
import '../../../../../core/money/money.dart';
import '../../../../../core/theme/vault_theme.dart';
import '../../../../../l10n/app_localizations.dart';

class CreditCardCard extends StatelessWidget {
  final int currentDebtSatang;
  final String nextCloseText;
  final VoidCallback onTap;
  final bool compact;

  const CreditCardCard({
    super.key,
    required this.currentDebtSatang,
    required this.nextCloseText,
    required this.onTap,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final hasDebt = currentDebtSatang > 0;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final closeBadge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1F354D) : const Color(0xFFD9EEFF),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        nextCloseText,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: VaultTheme.fontFamily,
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: isDark ? const Color(0xFF64B5F6) : const Color(0xFF1976D2),
        ),
      ),
    );

    final amountColor = hasDebt
        ? (isDark ? const Color(0xFF90CAF9) : const Color(0xFF1E4B75))
        : (isDark ? const Color(0xFF81C784) : const Color(0xFF2E8B57));

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF16212D) : const Color(0xFFEEF8FF),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isDark ? const Color(0xFF233547) : const Color(0xFFCCE7FC),
              width: 0.8,
            ),
            boxShadow: [
              BoxShadow(
                color: isDark ? Colors.black.withValues(alpha: 0.16) : const Color(0x081976D2),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          padding: EdgeInsets.all(compact ? 14 : 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Header
              Row(
                children: [
                  const Text('💳', style: TextStyle(fontSize: 13.5)),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      l10n?.creditCardSummary ?? 'บัตรเครดิต',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: compact ? 12.5 : 13,
                        fontWeight: FontWeight.w700,
                        color: isDark ? const Color(0xFF90CAF9) : const Color(0xFF1E4B75),
                      ),
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: isDark ? const Color(0xFF90CAF9) : const Color(0xFF2B79C2),
                    size: 18,
                  ),
                ],
              ),

              SizedBox(height: compact ? 8 : 10),

              if (compact) ...[
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    Money(currentDebtSatang).format(symbol: '฿'),
                    style: VaultTheme.tabular(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: amountColor,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                closeBadge,
              ] else ...[
                // Debt & Close Date
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          Money(currentDebtSatang).format(symbol: '฿'),
                          style: VaultTheme.tabular(
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                            color: amountColor,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    closeBadge,
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  hasDebt
                      ? (l10n?.creditCardPending ?? 'ยอดรอเรียกเก็บรอบบิลปัจจุบัน')
                      : (l10n?.creditCardNoDebt ?? 'ไม่มีหนี้ค้างชำระ ยอดเยี่ยมมาก! 🎉'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 11.5,
                    color: isDark ? const Color(0xFF8BA7C4) : const Color(0xFF537494),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
