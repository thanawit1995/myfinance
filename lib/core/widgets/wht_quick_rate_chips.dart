import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../money/wht_calculator.dart';
import '../theme/vault_theme.dart';

/// Compact boardless quick-select chips for withholding tax rates (e.g. 5%, 7%, 10%).
/// Uses integer-satang math via [WhtCalculator] and supports all 4 theme modes.
class WhtQuickRateChips extends StatelessWidget {
  final int baseSatang;
  final int currentWhtSatang;
  final void Function(int ratePercent, int computedWhtSatang) onSelectRate;
  final List<int> rates;
  final bool showClearChip;
  final VoidCallback? onClear;
  final String? emptyBaseHint;
  final bool showLabel;

  const WhtQuickRateChips({
    super.key,
    required this.baseSatang,
    required this.currentWhtSatang,
    required this.onSelectRate,
    this.rates = WhtCalculator.defaultRatePercents,
    this.showClearChip = false,
    this.onClear,
    this.emptyBaseHint,
    this.showLabel = false,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final isDark = VaultTheme.isDark(context);
    final accent = VaultTheme.accent(context);
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final border = VaultTheme.border(context);
    final surfaceSubtle = VaultTheme.surfaceSubtle(context);

    final matchedRate = WhtCalculator.detectMatchedRatePercent(
      baseSatang: baseSatang,
      whtSatang: currentWhtSatang,
      rates: rates,
    );
    final isClearSelected = showClearChip && currentWhtSatang == 0;

    final rowChildren = <Widget>[];
    if (showLabel) {
      rowChildren.add(
        Text(
          l10n?.whtQuickCalcLabel ?? (isThai ? 'คำนวณอัตโนมัติ' : 'Auto'),
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: secondaryText,
          ),
        ),
      );
      rowChildren.add(const SizedBox(width: 6));
    }

    if (showClearChip) {
      rowChildren.add(
        _RatePill(
          key: const Key('wht_rate_chip_0'),
          label: l10n?.whtRateNone ?? (isThai ? 'ไม่หัก' : '0%'),
          isSelected: isClearSelected,
          accent: accent,
          primaryText: primaryText,
          border: border,
          surfaceSubtle: surfaceSubtle,
          isDark: isDark,
          onTap: () => onClear?.call(),
        ),
      );
      if (rates.isNotEmpty) {
        rowChildren.add(const SizedBox(width: 6));
      }
    }

    for (int i = 0; i < rates.length; i++) {
      final rate = rates[i];
      final isSelected = matchedRate == rate;
      if (i > 0) {
        rowChildren.add(const SizedBox(width: 6));
      }
      rowChildren.add(
        _RatePill(
          key: Key('wht_rate_chip_$rate'),
          label: '$rate%',
          isSelected: isSelected,
          accent: accent,
          primaryText: primaryText,
          border: border,
          surfaceSubtle: surfaceSubtle,
          isDark: isDark,
          onTap: () {
            if (baseSatang <= 0) {
              final hint = emptyBaseHint ??
                  l10n?.whtEnterAmountFirst ??
                  (isThai
                      ? 'กรุณากรอกจำนวนเงินก่อนกดคำนวณภาษี'
                      : 'Please enter the amount first');
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  SnackBar(
                    content: Text(hint),
                    behavior: SnackBarBehavior.floating,
                    duration: const Duration(seconds: 2),
                  ),
                );
              return;
            }
            final computed = WhtCalculator.computeWhtSatang(
              baseSatang: baseSatang,
              ratePercent: rate,
            );
            onSelectRate(rate, computed);
          },
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Align(
        alignment: Alignment.centerLeft,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: rowChildren,
          ),
        ),
      ),
    );
  }
}

class _RatePill extends StatelessWidget {
  final String label;
  final bool isSelected;
  final Color accent;
  final Color primaryText;
  final Color border;
  final Color surfaceSubtle;
  final bool isDark;
  final VoidCallback onTap;

  const _RatePill({
    super.key,
    required this.label,
    required this.isSelected,
    required this.accent,
    required this.primaryText,
    required this.border,
    required this.surfaceSubtle,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          constraints: const BoxConstraints(minHeight: 26, minWidth: 38),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(
            color: isSelected
                ? accent.withValues(alpha: isDark ? 0.24 : 0.14)
                : surfaceSubtle.withValues(alpha: isDark ? 0.55 : 0.65),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: isSelected
                  ? accent.withValues(alpha: isDark ? 0.75 : 0.6)
                  : border.withValues(alpha: isDark ? 0.55 : 0.75),
              width: isSelected ? 1.0 : 0.75,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            maxLines: 1,
            style: VaultTheme.tabular(
              fontSize: 11.5,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
              color: isSelected ? accent : primaryText,
            ),
          ),
        ),
      ),
    );
  }
}
