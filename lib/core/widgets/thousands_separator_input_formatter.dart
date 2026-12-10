import 'dart:math' as math;
import 'package:flutter/services.dart';

/// Formats positive decimal monetary inputs in real time with thousand commas
/// (e.g., `1000` -> `1,000`, `1234567.5` -> `1,234,567.5`) while preserving
/// cursor position accurately during mid-string edits and deletions.
class ThousandsSeparatorInputFormatter extends TextInputFormatter {
  final int maxDecimalDigits;

  const ThousandsSeparatorInputFormatter({this.maxDecimalDigits = 2});

  /// Formats any raw numeric string (with or without commas) cleanly.
  static String formatRaw(String raw, {int maxDecimalDigits = 2}) {
    final sanitized = _sanitize(raw, maxDecimalDigits: maxDecimalDigits);
    return _formatSanitized(sanitized.text);
  }

  static ({String text, bool prependedZero}) _sanitize(
    String input, {
    required int maxDecimalDigits,
  }) {
    final buffer = StringBuffer();
    bool hasDot = false;
    int decimals = 0;

    for (int i = 0; i < input.length; i++) {
      final ch = input[i];
      if (ch == ',') continue;
      final code = ch.codeUnitAt(0);
      final isDigit = code >= 48 && code <= 57;
      if (isDigit) {
        if (hasDot) {
          if (decimals >= maxDecimalDigits) continue;
          decimals++;
        }
        buffer.write(ch);
      } else if (ch == '.' && maxDecimalDigits > 0 && !hasDot) {
        hasDot = true;
        buffer.write(ch);
      }
    }

    var cleaned = buffer.toString();
    if (cleaned.isEmpty) {
      return (text: '', prependedZero: false);
    }

    bool prependedZero = false;
    if (cleaned.startsWith('.')) {
      cleaned = '0$cleaned';
      prependedZero = true;
    }

    // Collapse redundant leading zeros on integer part unless before '.'
    final dotIdx = cleaned.indexOf('.');
    String intPart = dotIdx >= 0 ? cleaned.substring(0, dotIdx) : cleaned;
    final decPart = dotIdx >= 0 ? cleaned.substring(dotIdx) : '';

    if (intPart.length > 1) {
      intPart = intPart.replaceFirst(RegExp(r'^0+'), '');
      if (intPart.isEmpty) intPart = '0';
    }

    return (text: '$intPart$decPart', prependedZero: prependedZero);
  }

  static String _formatSanitized(String sanitized) {
    if (sanitized.isEmpty) return '';
    final dotIdx = sanitized.indexOf('.');
    final intPart = dotIdx >= 0 ? sanitized.substring(0, dotIdx) : sanitized;
    final decPart = dotIdx >= 0 ? sanitized.substring(dotIdx) : '';

    if (intPart.length <= 3) {
      return '$intPart$decPart';
    }

    final formattedInt = StringBuffer();
    final mod = intPart.length % 3;
    for (int i = 0; i < intPart.length; i++) {
      if (i > 0 && (i - mod) % 3 == 0) {
        formattedInt.write(',');
      }
      formattedInt.write(intPart[i]);
    }
    return '$formattedInt$decPart';
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final raw = newValue.text;
    if (raw.isEmpty) {
      return const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
    }

    final rawCursor = newValue.selection.isValid
        ? math.min(math.max(0, newValue.selection.end), raw.length)
        : raw.length;
    final prefixRaw = raw.substring(0, rawCursor);

    final fullSanitized = _sanitize(raw, maxDecimalDigits: maxDecimalDigits);
    final formatted = _formatSanitized(fullSanitized.text);

    // Count how many non-comma valid tokens existed before the cursor
    final prefixSanitized = _sanitize(prefixRaw, maxDecimalDigits: maxDecimalDigits);
    int targetTokens = prefixSanitized.text.length;
    if (fullSanitized.prependedZero && !prefixSanitized.prependedZero && prefixSanitized.text.isEmpty && raw.startsWith('.')) {
      targetTokens = 0;
    }

    int cursorOffset = 0;
    int seenTokens = 0;
    while (cursorOffset < formatted.length && seenTokens < targetTokens) {
      if (formatted[cursorOffset] != ',') {
        seenTokens++;
      }
      cursorOffset++;
    }

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(
        offset: math.min(cursorOffset, formatted.length),
      ),
    );
  }
}
