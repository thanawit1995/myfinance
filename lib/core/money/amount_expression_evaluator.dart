import 'package:decimal/decimal.dart';
import '../widgets/thousands_separator_input_formatter.dart';

/// Result of evaluating an inline monetary arithmetic expression using exact
/// [Decimal] math (never `double`/`float`) and rounding to integer satang.
class AmountEvalResult {
  final bool isValid;
  final bool isDivisionByZero;
  final bool isNegativeOrZero;
  final int? satang;
  final Decimal? decimalValue;
  final String? formattedAmount;

  const AmountEvalResult._({
    required this.isValid,
    this.isDivisionByZero = false,
    this.isNegativeOrZero = false,
    this.satang,
    this.decimalValue,
    this.formattedAmount,
  });

  factory AmountEvalResult.valid({
    required int satang,
    required Decimal decimalValue,
    required String formattedAmount,
  }) {
    return AmountEvalResult._(
      isValid: true,
      isNegativeOrZero: satang <= 0,
      satang: satang,
      decimalValue: decimalValue,
      formattedAmount: formattedAmount,
    );
  }

  const factory AmountEvalResult.divisionByZero() = _DivisionByZeroResult;

  const factory AmountEvalResult.invalid() = _InvalidResult;
}

class _DivisionByZeroResult extends AmountEvalResult {
  const _DivisionByZeroResult()
      : super._(isValid: false, isDivisionByZero: true);
}

class _InvalidResult extends AmountEvalResult {
  const _InvalidResult() : super._(isValid: false);
}

/// Evaluates monetary expressions like `1,250+350×2`, `840÷2`, `(450+150)/3`
/// using exact [Decimal] arithmetic and integer satang rounding.
class AmountExpressionEvaluator {
  AmountExpressionEvaluator._();

  static final Decimal _hundred = Decimal.fromInt(100);
  static final Decimal _two = Decimal.fromInt(2);

  static const Set<String> _operatorChars = {'+', '-', '−', '*', '×', '/', '÷'};

  /// Returns true if [input] contains any arithmetic operator (`+`, `−`, `×`, `÷`, etc.).
  static bool hasOperator(String input) {
    final normalized = _normalize(input);
    for (int i = 0; i < normalized.length; i++) {
      final ch = normalized[i];
      if (_isBinaryOperator(ch)) {
        // Ignore a single leading unary minus/plus if there are no other operators
        if (i == 0 && (ch == '+' || ch == '-')) continue;
        return true;
      }
      if (ch == '(' || ch == ')') return true;
    }
    return false;
  }

  /// Evaluates [input] strictly. Trailing dangling operators are treated as invalid.
  static AmountEvalResult evaluate(String input) {
    final normalized = _normalize(input);
    if (normalized.isEmpty) return const AmountEvalResult.invalid();
    return _evaluateNormalized(normalized);
  }

  /// Evaluates [input] for live preview while typing.
  /// If the user has a trailing operator (e.g. `450+`), strips trailing operators
  /// so the live preview stays stable (`= 450`) instead of flickering invalid.
  static AmountEvalResult evaluateForPreview(String input) {
    var normalized = _normalize(input);
    if (normalized.isEmpty) return const AmountEvalResult.invalid();

    // Strip dangling trailing operators / open parens for live preview only
    while (normalized.isNotEmpty &&
        (_isBinaryOperator(normalized[normalized.length - 1]) ||
            normalized[normalized.length - 1] == '(')) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    if (normalized.isEmpty) return const AmountEvalResult.invalid();

    // Auto-close unmatched open parentheses for preview
    int openCount = 0;
    for (int i = 0; i < normalized.length; i++) {
      if (normalized[i] == '(') openCount++;
      if (normalized[i] == ')') openCount--;
    }
    if (openCount > 0) {
      normalized = '$normalized${')' * openCount}';
    }

    return _evaluateNormalized(normalized);
  }

  /// Formats an integer satang amount for the amount input box (with commas,
  /// dropping `.00` when exact whole units, keeping 2 decimals otherwise).
  static String formatSatangForInput(int satang) {
    final isNegative = satang < 0;
    final absSatang = satang.abs();
    final whole = absSatang ~/ 100;
    final frac = absSatang % 100;
    final raw = frac == 0
        ? '$whole'
        : '$whole.${frac.toString().padLeft(2, '0')}';
    final formatted = ThousandsSeparatorInputFormatter.formatRaw(raw);
    return isNegative ? '-$formatted' : formatted;
  }

  /// Appends a display operator (`+`, `−`, `×`, `÷`) cleanly onto [current].
  /// Replaces a trailing operator if the user switches operators consecutively.
  static String appendOperator(String current, String displayOperator) {
    final trimmed = current.trim();
    if (trimmed.isEmpty) return '';

    final op = _toDisplayOperator(displayOperator);
    final last = trimmed[trimmed.length - 1];
    if (_operatorChars.contains(last)) {
      return '${trimmed.substring(0, trimmed.length - 1)}$op';
    }
    if (last == '.') {
      return '${trimmed.substring(0, trimmed.length - 1)}$op';
    }
    return '$trimmed$op';
  }

  /// Applies quick `÷2` split to [current]:
  /// - If [current] is a plain number like `840`, returns `840÷2`.
  /// - If [current] already has an expression like `840+60` or `840÷2`,
  ///   evaluates it first (`900` / `420`) and appends `÷2` (`900÷2` / `420÷2`)
  ///   so splitting 2, 3, or 4 ways is transparent and exact.
  static String applyQuickDivideByTwo(String current) {
    final trimmed = current.trim();
    if (trimmed.isEmpty) return '';

    if (!hasOperator(trimmed)) {
      final clean = trimmed.endsWith('.')
          ? trimmed.substring(0, trimmed.length - 1)
          : trimmed;
      if (clean.isEmpty) return '';
      return '$clean÷2';
    }

    final eval = evaluateForPreview(trimmed);
    if (!eval.isValid || eval.satang == null || eval.satang! <= 0) {
      return trimmed;
    }
    return '${eval.formattedAmount!}÷2';
  }

  /// Evaluates [current] and returns the formatted result string (or [current] if invalid).
  static String applyEquals(String current) {
    final eval = evaluateForPreview(current);
    if (!eval.isValid || eval.formattedAmount == null) {
      return current;
    }
    return eval.formattedAmount!;
  }

  /// Evaluates [current] divided by 2 directly into satang (helper for unit tests).
  static AmountEvalResult evaluateHalved(String current) {
    final base = evaluate(current);
    if (!base.isValid || base.decimalValue == null) return base;
    final halved = (base.decimalValue! / _two).toDecimal(scaleOnInfinitePrecision: 10);
    final satang = (halved * _hundred).round().toBigInt().toInt();
    return AmountEvalResult.valid(
      satang: satang,
      decimalValue: halved,
      formattedAmount: formatSatangForInput(satang),
    );
  }

  static String _toDisplayOperator(String op) {
    switch (op) {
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

  static String _normalize(String input) {
    return input
        .replaceAll(',', '')
        .replaceAll(' ', '')
        .replaceAll('−', '-')
        .replaceAll('×', '*')
        .replaceAll('÷', '/')
        .trim();
  }

  static bool _isBinaryOperator(String ch) {
    return ch == '+' || ch == '-' || ch == '*' || ch == '/';
  }

  static AmountEvalResult _evaluateNormalized(String expr) {
    try {
      final parser = _DecimalExpressionParser(expr);
      final value = parser.parseExpression();
      if (!parser.isAtEnd) {
        return const AmountEvalResult.invalid();
      }
      final satang = (value * _hundred).round().toBigInt().toInt();
      return AmountEvalResult.valid(
        satang: satang,
        decimalValue: value,
        formattedAmount: formatSatangForInput(satang),
      );
    } on _DivisionByZeroException {
      return const AmountEvalResult.divisionByZero();
    } catch (_) {
      return const AmountEvalResult.invalid();
    }
  }
}

class _DivisionByZeroException implements Exception {}

/// Recursive-descent parser for exact [Decimal] arithmetic:
///   expression := term (('+' | '-') term)*
///   term       := unary (('*' | '/') unary)*
///   unary      := ('+' | '-') unary | primary
///   primary    := NUMBER | '(' expression ')'
class _DecimalExpressionParser {
  final String _input;
  int _pos = 0;

  _DecimalExpressionParser(this._input);

  bool get isAtEnd => _pos >= _input.length;

  String get _current => _input[_pos];

  Decimal parseExpression() {
    var left = _parseTerm();
    while (!isAtEnd && (_current == '+' || _current == '-')) {
      final op = _current;
      _pos++;
      final right = _parseTerm();
      left = op == '+' ? left + right : left - right;
    }
    return left;
  }

  Decimal _parseTerm() {
    var left = _parseUnary();
    while (!isAtEnd && (_current == '*' || _current == '/')) {
      final op = _current;
      _pos++;
      final right = _parseUnary();
      if (op == '*') {
        left = left * right;
      } else {
        if (right == Decimal.zero) {
          throw _DivisionByZeroException();
        }
        left = (left / right).toDecimal(scaleOnInfinitePrecision: 10);
      }
    }
    return left;
  }

  Decimal _parseUnary() {
    if (!isAtEnd && _current == '+') {
      _pos++;
      return _parseUnary();
    }
    if (!isAtEnd && _current == '-') {
      _pos++;
      return -_parseUnary();
    }
    return _parsePrimary();
  }

  Decimal _parsePrimary() {
    if (isAtEnd) {
      throw const FormatException('Unexpected end of expression');
    }

    if (_current == '(') {
      _pos++;
      final val = parseExpression();
      if (isAtEnd || _current != ')') {
        throw const FormatException('Missing closing parenthesis');
      }
      _pos++;
      return val;
    }

    return _parseNumber();
  }

  Decimal _parseNumber() {
    final start = _pos;
    bool hasDot = false;
    bool hasDigit = false;

    while (!isAtEnd) {
      final code = _input.codeUnitAt(_pos);
      if (code >= 48 && code <= 57) {
        hasDigit = true;
        _pos++;
      } else if (_current == '.' && !hasDot) {
        hasDot = true;
        _pos++;
      } else {
        break;
      }
    }

    if (!hasDigit) {
      throw FormatException('Expected number at position $start');
    }

    var token = _input.substring(start, _pos);
    if (token.startsWith('.')) {
      token = '0$token';
    }
    if (token.endsWith('.')) {
      token = '${token}0';
    }
    return Decimal.parse(token);
  }
}
