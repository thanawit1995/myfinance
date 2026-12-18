import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'thousands_separator_input_formatter.dart';

/// Formats inline monetary arithmetic expressions in real time:
/// - Plain numbers behave identically to [ThousandsSeparatorInputFormatter]
///   (e.g., `1250.5` -> `1,250.5`).
/// - Arithmetic expressions normalize ASCII operators (`-`, `*`, `/`) into
///   clean display symbols (`−`, `×`, `÷`), format each numeric operand with
///   thousands commas (e.g., `1200+350*2` -> `1,200+350×2`), prevent invalid
///   consecutive operators, and preserve cursor position accurately.
class AmountExpressionInputFormatter extends TextInputFormatter {
  final int maxDecimalDigits;

  const AmountExpressionInputFormatter({this.maxDecimalDigits = 2});

  static String formatExpression(String raw, {int maxDecimalDigits = 2}) {
    return _format(raw, maxDecimalDigits: maxDecimalDigits);
  }

  static bool _isOperator(String ch) {
    return ch == '+' ||
        ch == '-' ||
        ch == '−' ||
        ch == '*' ||
        ch == '×' ||
        ch == '/' ||
        ch == '÷';
  }

  static String _displayOp(String ch) {
    switch (ch) {
      case '-':
      case '−':
        return '−';
      case '*':
      case '×':
        return '×';
      case '/':
      case '÷':
        return '÷';
      default:
        return '+';
    }
  }

  static String _format(String input, {required int maxDecimalDigits}) {
    if (input.isEmpty) return '';

    final tokens = <String>[];
    final currentNum = StringBuffer();

    void flushNumber() {
      if (currentNum.isEmpty) return;
      final formatted = ThousandsSeparatorInputFormatter.formatRaw(
        currentNum.toString(),
        maxDecimalDigits: maxDecimalDigits,
      );
      if (formatted.isNotEmpty) {
        tokens.add(formatted);
      }
      currentNum.clear();
    }

    for (int i = 0; i < input.length; i++) {
      final ch = input[i];
      if (ch == ',' || ch == ' ') continue;

      final code = ch.codeUnitAt(0);
      final isDigit = code >= 48 && code <= 57;
      if (isDigit || (ch == '.' && maxDecimalDigits > 0)) {
        currentNum.write(ch);
      } else if (_isOperator(ch)) {
        flushNumber();
        if (tokens.isEmpty) {
          // Do not allow leading operators on empty input
          continue;
        }
        final display = _displayOp(ch);
        final prev = tokens.last;
        if (_isOperator(prev)) {
          // Replace previous operator cleanly
          tokens[tokens.length - 1] = display;
        } else if (prev == '(') {
          // Ignore operator directly after '('
          continue;
        } else {
          tokens.add(display);
        }
      } else if (ch == '(') {
        flushNumber();
        if (tokens.isEmpty || _isOperator(tokens.last) || tokens.last == '(') {
          tokens.add('(');
        }
      } else if (ch == ')') {
        flushNumber();
        if (tokens.isNotEmpty && !_isOperator(tokens.last) && tokens.last != '(') {
          // Only allow ')' if there is an unmatched '('
          final opens = tokens.where((t) => t == '(').length;
          final closes = tokens.where((t) => t == ')').length;
          if (opens > closes) {
            tokens.add(')');
          }
        }
      }
    }

    flushNumber();
    return tokens.join();
  }

  static int _countMeaningfulChars(String text) {
    int count = 0;
    for (int i = 0; i < text.length; i++) {
      final ch = text[i];
      if (ch != ',' && ch != ' ') {
        count++;
      }
    }
    return count;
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

    final formatted = _format(raw, maxDecimalDigits: maxDecimalDigits);
    final prefixFormatted = _format(prefixRaw, maxDecimalDigits: maxDecimalDigits);
    final targetTokens = _countMeaningfulChars(prefixFormatted);

    int cursorOffset = 0;
    int seenTokens = 0;
    while (cursorOffset < formatted.length && seenTokens < targetTokens) {
      if (formatted[cursorOffset] != ',' && formatted[cursorOffset] != ' ') {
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
