import 'package:flutter/material.dart';
import '../../l10n/app_localizations.dart';
import '../money/amount_expression_evaluator.dart';
import '../theme/vault_theme.dart';
import 'amount_expression_input_formatter.dart';

/// Compact, high-contrast inline calculator bar for monetary TextFields.
///
/// Supports `+`, `−`, `×`, `÷`, quick `÷2`, backspace (`⌫`), and `=`,
/// plus a live result preview powered by exact [Decimal] arithmetic.
/// Designed for all 4 color modes (VAULT / Lumi × Light / Dark) and Special
/// Project Mode, with ≥ 44px touch targets for mobile devices.
class CalculatorAmountBar extends StatelessWidget {
  final TextEditingController controller;
  final String currencySymbol;
  final bool isExpanded;
  final VoidCallback? onChanged;
  final Color? accentColor;
  final bool isSpecialProjectMode;
  final int maxDecimalDigits;

  const CalculatorAmountBar({
    super.key,
    required this.controller,
    this.currencySymbol = '฿',
    required this.isExpanded,
    this.onChanged,
    this.accentColor,
    this.isSpecialProjectMode = false,
    this.maxDecimalDigits = 2,
  });

  void _setText(String nextText) {
    controller.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: nextText.length),
    );
    onChanged?.call();
  }

  void _handleOperator(String op) {
    final next = AmountExpressionEvaluator.appendOperator(controller.text, op);
    if (next != controller.text) {
      _setText(next);
    }
  }

  void _handleDivideByTwo() {
    final next = AmountExpressionEvaluator.applyQuickDivideByTwo(controller.text);
    if (next != controller.text) {
      _setText(next);
    }
  }

  void _handleBackspace() {
    final text = controller.text;
    if (text.isEmpty) return;

    final sel = controller.selection;
    String rawNext;
    if (sel.isValid && sel.start != sel.end) {
      rawNext = text.replaceRange(sel.start, sel.end, '');
    } else if (sel.isValid && sel.start > 0 && sel.start <= text.length) {
      rawNext = text.substring(0, sel.start - 1) + text.substring(sel.start);
    } else {
      rawNext = text.substring(0, text.length - 1);
    }

    final formatted = AmountExpressionInputFormatter.formatExpression(
      rawNext,
      maxDecimalDigits: maxDecimalDigits,
    );
    _setText(formatted);
  }

  void _handleEquals() {
    final next = AmountExpressionEvaluator.applyEquals(controller.text);
    if (next != controller.text) {
      _setText(next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDark = VaultTheme.isDark(context);

    final effectiveAccent = accentColor ??
        (isSpecialProjectMode
            ? (isDark ? const Color(0xFF7DD3FC) : const Color(0xFF0284C7))
            : VaultTheme.accent(context));

    final buttonBg = isSpecialProjectMode
        ? (isDark
            ? const Color(0xFF16324B)
            : Colors.white.withValues(alpha: 0.92))
        : VaultTheme.surface(context);

    final buttonBorder = isSpecialProjectMode
        ? (isDark
            ? const Color(0xFF38BDF8).withValues(alpha: 0.45)
            : const Color(0xFF7DD3FC))
        : VaultTheme.border(context);

    final buttonText = isSpecialProjectMode
        ? (isDark ? const Color(0xFFE0F2FE) : const Color(0xFF0C4A6E))
        : VaultTheme.primaryText(context);

    final equalsFg = isDark ? const Color(0xFF111827) : Colors.white;
    final errorColor = VaultTheme.negative(context);

    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final text = value.text;
        final hasOp = AmountExpressionEvaluator.hasOperator(text);
        final shouldShow = isExpanded || hasOp;

        return AnimatedSize(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: !shouldShow
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (hasOp) ...[
                        _buildPreviewRow(
                          context: context,
                          text: text,
                          l10n: l10n,
                          isDark: isDark,
                          accent: effectiveAccent,
                          errorColor: errorColor,
                          buttonBg: buttonBg,
                          buttonBorder: buttonBorder,
                        ),
                        const SizedBox(height: 6),
                      ],
                      Row(
                        children: [
                          _buildOpButton(
                            label: '+',
                            tooltip: '+',
                            bg: buttonBg,
                            border: buttonBorder,
                            fg: buttonText,
                            onTap: () => _handleOperator('+'),
                          ),
                          const SizedBox(width: 4),
                          _buildOpButton(
                            label: '−',
                            tooltip: '−',
                            bg: buttonBg,
                            border: buttonBorder,
                            fg: buttonText,
                            onTap: () => _handleOperator('−'),
                          ),
                          const SizedBox(width: 4),
                          _buildOpButton(
                            label: '×',
                            tooltip: '×',
                            bg: buttonBg,
                            border: buttonBorder,
                            fg: buttonText,
                            onTap: () => _handleOperator('×'),
                          ),
                          const SizedBox(width: 4),
                          _buildOpButton(
                            label: '÷',
                            tooltip: '÷',
                            bg: buttonBg,
                            border: buttonBorder,
                            fg: buttonText,
                            onTap: () => _handleOperator('÷'),
                          ),
                          const SizedBox(width: 4),
                          _buildOpButton(
                            label: '÷2',
                            tooltip: l10n?.calculatorDivideByTwoTooltip ?? 'หารครึ่ง (÷2)',
                            bg: effectiveAccent.withValues(alpha: isDark ? 0.22 : 0.12),
                            border: effectiveAccent.withValues(alpha: 0.45),
                            fg: effectiveAccent,
                            fontSize: 13.5,
                            onTap: _handleDivideByTwo,
                          ),
                          const SizedBox(width: 4),
                          _buildIconButton(
                            icon: Icons.backspace_outlined,
                            tooltip: l10n?.calculatorBackspaceTooltip ?? 'ลบทีละตัว',
                            bg: buttonBg,
                            border: buttonBorder,
                            fg: VaultTheme.secondaryText(context),
                            onTap: _handleBackspace,
                          ),
                          const SizedBox(width: 4),
                          _buildOpButton(
                            label: '=',
                            tooltip: l10n?.calculatorApplyTooltip ?? 'คำนวณผลลัพธ์ (=)',
                            bg: hasOp ? effectiveAccent : buttonBg,
                            border: hasOp ? effectiveAccent : buttonBorder,
                            fg: hasOp ? equalsFg : effectiveAccent,
                            onTap: _handleEquals,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
        );
      },
    );
  }

  Widget _buildPreviewRow({
    required BuildContext context,
    required String text,
    required AppLocalizations? l10n,
    required bool isDark,
    required Color accent,
    required Color errorColor,
    required Color buttonBg,
    required Color buttonBorder,
  }) {
    final preview = AmountExpressionEvaluator.evaluateForPreview(text);
    final isError = !preview.isValid || preview.isDivisionByZero;
    final symbol = currencySymbol.trim();

    final String message;
    if (preview.isDivisionByZero) {
      message = l10n?.calculatorDivByZeroError ?? 'หารด้วย 0 ไม่ได้';
    } else if (!preview.isValid || preview.formattedAmount == null) {
      message = l10n?.calculatorInvalidExpression ?? 'สูตรคำนวณไม่ถูกต้อง';
    } else {
      final prefix = l10n?.calculatorPreviewPrefix ?? 'ผลลัพธ์';
      message = '$prefix = $symbol${preview.formattedAmount}';
    }

    return Material(
      color: isError
          ? errorColor.withValues(alpha: isDark ? 0.18 : 0.10)
          : buttonBg,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: isError ? null : _handleEquals,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isError
                  ? errorColor.withValues(alpha: 0.5)
                  : buttonBorder,
              width: 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                isError ? Icons.error_outline_rounded : Icons.calculate_rounded,
                size: 16,
                color: isError ? errorColor : accent,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  message,
                  style: VaultTheme.tabular(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: isError ? errorColor : VaultTheme.primaryText(context),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (!isError)
                Icon(
                  Icons.check_circle_outline_rounded,
                  size: 16,
                  color: accent,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOpButton({
    required String label,
    required String tooltip,
    required Color bg,
    required Color border,
    required Color fg,
    required VoidCallback onTap,
    double fontSize = 17,
  }) {
    return Expanded(
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(10),
            child: Container(
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: border, width: 1),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: VaultTheme.tabular(
                    fontSize: fontSize,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildIconButton({
    required IconData icon,
    required String tooltip,
    required Color bg,
    required Color border,
    required Color fg,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(10),
            child: Container(
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: border, width: 1),
              ),
              child: Icon(icon, size: 18, color: fg),
            ),
          ),
        ),
      ),
    );
  }
}
