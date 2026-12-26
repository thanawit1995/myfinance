import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/database/app_database.dart';
import '../../../core/money/money.dart';
import '../../../core/theme/vault_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/investment_tx_helper.dart';
import 'portfolio_screen.dart';

/// Shared read-only modal for transactions owned by the investment portfolio
/// (buy/sell lots or dividends/interest). Prevents direct editing in the general
/// ledger and routes users straight to the relevant Investments tab.
Future<void> showInvestmentLinkedTxDialog(
  BuildContext context,
  Transaction tx, {
  Future<void> Function()? onDelete,
  VoidCallback? onReturnedFromPortfolio,
}) async {
  final l10n = AppLocalizations.of(context);
  final isThai = Localizations.localeOf(context).languageCode == 'th';
  final isBuy = InvestmentTxHelper.isInvestmentBuy(tx);
  final isSell = InvestmentTxHelper.isInvestmentSell(tx);
  final isIncome = InvestmentTxHelper.isInvestmentIncome(tx);

  final typeLabel = isBuy
      ? (l10n?.invLinkedBuyTitle ?? (isThai ? 'ซื้อสินทรัพย์ลงทุน' : 'Buy Investment Asset'))
      : (isSell
          ? (l10n?.invLinkedSellTitle ?? (isThai ? 'ขายสินทรัพย์ลงทุน' : 'Sell Investment Asset'))
          : (l10n?.invLinkedIncomeTitle ?? (isThai ? 'เงินปันผล / ดอกเบี้ย' : 'Dividend / Interest')));

  final infoMessage = isIncome
      ? (l10n?.invLinkedIncomeInfo ??
          (isThai
              ? 'รายการนี้เชื่อมโยงกับประวัติปันผลในพอร์ตการลงทุน เพื่อรักษาความถูกต้องของภาษีและยอดสรุป กรุณาแก้ไขหรือลบผ่านแท็บ "ปันผล/ดอกเบี้ย" ในเมนูการลงทุน'
              : 'This transaction is linked to your dividend history. Please edit or delete it from the Dividends tab in Investments.'))
      : (l10n?.invLinkedTradeInfo ??
          (isThai
              ? 'รายการนี้เชื่อมโยงกับพอร์ตการลงทุน เพื่อรักษาความถูกต้องของข้อมูล FIFO และกำไร/ขาดทุน กรุณาจัดการผ่านเมนูการลงทุน'
              : 'This transaction is linked to your investment portfolio. Please manage it from the Investments menu.'));

  final targetTab = isIncome ? 3 : 2;
  final dateStr = DateFormat('d MMM yyyy, HH:mm').format(tx.transactionDate.toLocal());
  final origMoney = Money(tx.amountOriginalSatang);
  final origText = tx.currencyCode == 'THB'
      ? origMoney.format(symbol: '฿')
      : (tx.currencyCode == 'USD'
          ? origMoney.format(symbol: '\$')
          : '${origMoney.format(symbol: '')} ${tx.currencyCode}');
  final thbText = Money(tx.amountThbSatang).format(symbol: '฿');

  await showDialog<void>(
    context: context,
    builder: (ctx) {
      final isDark = VaultTheme.isDark(ctx);
      final primaryText = VaultTheme.primaryText(ctx);
      final secondaryText = VaultTheme.secondaryText(ctx);
      final accent = VaultTheme.accent(ctx);
      final positive = VaultTheme.positive(ctx);
      final negative = VaultTheme.negative(ctx);
      final surface = VaultTheme.surface(ctx);
      final border = VaultTheme.border(ctx);
      final iconColor = isIncome ? positive : accent;

      return AlertDialog(
        backgroundColor: surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: border.withValues(alpha: isDark ? 0.5 : 0.7), width: 0.7),
        ),
        titlePadding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
        contentPadding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        title: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: isDark ? 0.2 : 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                isIncome ? Icons.payments_outlined : Icons.show_chart_rounded,
                color: iconColor,
                size: 19,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                typeLabel,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: VaultTheme.fontFamily,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: primaryText,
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
              if (tx.note != null && tx.note!.trim().isNotEmpty) ...[
                Text(
                  tx.note!.trim(),
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                    color: primaryText,
                  ),
                ),
                const SizedBox(height: 10),
              ],
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: VaultTheme.surfaceSubtle(ctx).withValues(alpha: isDark ? 0.45 : 0.55),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    _detailRow(ctx, isThai ? 'วันที่ทำรายการ' : 'Date', dateStr),
                    _detailRow(ctx, isThai ? 'มูลค่าเดิม' : 'Original Amount', origText),
                    if (tx.currencyCode != 'THB') ...[
                      _detailRow(ctx, isThai ? 'อัตราแลกเปลี่ยน' : 'FX Rate', tx.fxRate),
                      _detailRow(
                        ctx,
                        isIncome
                            ? (l10n?.whtNetCreditedLabel ?? (isThai ? 'ยอดสุทธิเข้าบัญชีจริง' : 'Net THB'))
                            : (isThai ? 'มูลค่าเงินบาท' : 'THB Amount'),
                        thbText,
                      ),
                    ],
                    if (!isIncome && tx.feeThbSatang > 0)
                      _detailRow(ctx, isThai ? 'ค่าธรรมเนียม' : 'Fee', Money(tx.feeThbSatang).format(symbol: '฿')),
                    if (tx.withholdingTaxSatang > 0)
                      _detailRow(
                        ctx,
                        l10n?.whtShortLabel ?? (isThai ? 'หัก ณ ที่จ่าย' : 'WHT'),
                        Money(tx.withholdingTaxSatang).format(symbol: '฿'),
                        valueColor: isDark ? const Color(0xFFFBBF24) : Colors.orange.shade800,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isDark ? 0.14 : 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: accent.withValues(alpha: isDark ? 0.35 : 0.25),
                    width: 0.75,
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.lock_outline_rounded, color: accent, size: 16),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        infoMessage,
                        style: TextStyle(
                          fontFamily: VaultTheme.fontFamily,
                          fontSize: 11.5,
                          height: 1.4,
                          color: secondaryText,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 8,
            children: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(isThai ? 'ปิด' : 'Close'),
              ),
              if (onDelete != null)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: negative,
                    side: BorderSide(color: negative.withValues(alpha: 0.45)),
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: Icon(Icons.delete_outline, size: 16, color: negative),
                  label: Text(isThai ? 'ลบรายการ' : 'Delete'),
                  onPressed: () async {
                    Navigator.of(ctx).pop();
                    await onDelete();
                  },
                ),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: isDark ? const Color(0xFF161311) : Colors.white,
                  visualDensity: VisualDensity.compact,
                ),
                icon: const Icon(Icons.open_in_new_rounded, size: 16),
                label: Text(l10n?.invOpenInvestments ?? (isThai ? 'ไปที่เมนูลงทุน' : 'Open Investments')),
                onPressed: () async {
                  Navigator.of(ctx).pop();
                  await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => PortfolioScreen(initialTab: targetTab),
                    ),
                  );
                  onReturnedFromPortfolio?.call();
                },
              ),
            ],
          ),
        ],
      );
    },
  );
}

Widget _detailRow(BuildContext context, String label, String value, {Color? valueColor}) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: VaultTheme.fontFamily,
              fontSize: 12,
              color: VaultTheme.secondaryText(context),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: VaultTheme.tabular(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: valueColor ?? VaultTheme.primaryText(context),
            ),
          ),
        ),
      ],
    ),
  );
}
