import 'package:flutter/material.dart';
import '../../../../../core/money/money.dart';
import '../../../../../core/theme/vault_theme.dart';
import '../../../../../l10n/app_localizations.dart';

class PortfolioCard extends StatelessWidget {
  final int portfolioValueSatang;
  final double returnPercent;
  final VoidCallback onTap;
  final bool compact;

  const PortfolioCard({
    super.key,
    required this.portfolioValueSatang,
    required this.returnPercent,
    required this.onTap,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isPositive = returnPercent >= 0;
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final badgeColor = isPositive
        ? (isDark ? const Color(0xFF81C784) : const Color(0xFF2E8B57))
        : const Color(0xFFE64A63);

    final returnBadge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: isPositive
            ? (isDark ? const Color(0xFF1D3B2A) : const Color(0xFFDCF3E4))
            : (isDark ? const Color(0xFF3F1D24) : const Color(0xFFFFE0E5)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isPositive ? Icons.arrow_drop_up_rounded : Icons.arrow_drop_down_rounded,
            size: 15,
            color: badgeColor,
          ),
          Text(
            '${isPositive ? '+' : ''}${returnPercent.toStringAsFixed(2)}%',
            style: VaultTheme.tabular(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: badgeColor,
            ),
          ),
        ],
      ),
    );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF15231B) : const Color(0xFFF0FAF2),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isDark ? const Color(0xFF1F382B) : const Color(0xFFCEECD8),
              width: 0.8,
            ),
            boxShadow: [
              BoxShadow(
                color: isDark ? Colors.black.withValues(alpha: 0.16) : const Color(0x082E8B57),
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
                  const Text('📈', style: TextStyle(fontSize: 13.5)),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      l10n?.portfolio ?? 'พอร์ตการลงทุน',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: compact ? 12.5 : 13,
                        fontWeight: FontWeight.w700,
                        color: isDark ? const Color(0xFFA5D6A7) : const Color(0xFF1E5236),
                      ),
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: isDark ? const Color(0xFFA5D6A7) : const Color(0xFF2E8B57),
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
                    Money(portfolioValueSatang).format(symbol: '฿'),
                    style: VaultTheme.tabular(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: isDark ? const Color(0xFFA5D6A7) : const Color(0xFF1E5236),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                returnBadge,
              ] else ...[
                // Portfolio Value & Return Badge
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
                          Money(portfolioValueSatang).format(symbol: '฿'),
                          style: VaultTheme.tabular(
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                            color: isDark ? const Color(0xFFA5D6A7) : const Color(0xFF1E5236),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    returnBadge,
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  isThai ? 'มูลค่าสินทรัพย์การลงทุนปัจจุบัน' : 'Current portfolio asset value',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 11.5,
                    color: isDark ? const Color(0xFF8EAFA0) : const Color(0xFF5A7B69),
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
