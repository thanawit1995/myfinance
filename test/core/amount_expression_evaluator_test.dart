import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/core/money/amount_expression_evaluator.dart';
import 'package:myfinance/core/widgets/amount_expression_input_formatter.dart';

void main() {
  group('AmountExpressionEvaluator', () {
    test('evaluates plain integers and decimals with commas into exact satang', () {
      final r1 = AmountExpressionEvaluator.evaluate('1,250');
      expect(r1.isValid, isTrue);
      expect(r1.satang, 125000);
      expect(r1.formattedAmount, '1,250');
      expect(AmountExpressionEvaluator.hasOperator('1,250'), isFalse);

      final r2 = AmountExpressionEvaluator.evaluate('1,250.50');
      expect(r2.isValid, isTrue);
      expect(r2.satang, 125050);
      expect(r2.formattedAmount, '1,250.50');
    });

    test('evaluates addition, subtraction, multiplication, and division accurately', () {
      expect(AmountExpressionEvaluator.evaluate('120+85').satang, 20500);
      expect(AmountExpressionEvaluator.evaluate('1,000−250.50').satang, 74950);
      expect(AmountExpressionEvaluator.evaluate('1,000-250.50').satang, 74950);
      expect(AmountExpressionEvaluator.evaluate('45×3').satang, 13500);
      expect(AmountExpressionEvaluator.evaluate('45*3').satang, 13500);
      expect(AmountExpressionEvaluator.evaluate('840÷2').satang, 42000);
      expect(AmountExpressionEvaluator.evaluate('840/2').satang, 42000);
    });

    test('respects operator precedence and parentheses', () {
      expect(AmountExpressionEvaluator.evaluate('100+50×2').satang, 20000);
      expect(AmountExpressionEvaluator.evaluate('(100+50)×2').satang, 30000);
      expect(AmountExpressionEvaluator.evaluate('1,000−100÷4').satang, 97500);
    });

    test('avoids floating-point precision drift using Decimal math', () {
      // Classic IEEE-754 double bug: 0.1 + 0.2 = 0.30000000000000004
      final res = AmountExpressionEvaluator.evaluate('0.1+0.2');
      expect(res.isValid, isTrue);
      expect(res.satang, 30);
      expect(res.formattedAmount, '0.30');

      // Repeating decimal rounded cleanly to satang
      final third = AmountExpressionEvaluator.evaluate('100÷3');
      expect(third.isValid, isTrue);
      expect(third.satang, 3333);
      expect(third.formattedAmount, '33.33');

      // 100 ÷ 3 × 3 recovers exact 100.00
      final roundTrip = AmountExpressionEvaluator.evaluate('100÷3×3');
      expect(roundTrip.isValid, isTrue);
      expect(roundTrip.satang, 10000);
      expect(roundTrip.formattedAmount, '100');
    });

    test('detects division by zero and negative/zero results', () {
      final divZero = AmountExpressionEvaluator.evaluate('500÷0');
      expect(divZero.isValid, isFalse);
      expect(divZero.isDivisionByZero, isTrue);

      final zeroRes = AmountExpressionEvaluator.evaluate('100−100');
      expect(zeroRes.isValid, isTrue);
      expect(zeroRes.satang, 0);
      expect(zeroRes.isNegativeOrZero, isTrue);

      final negRes = AmountExpressionEvaluator.evaluate('100−250');
      expect(negRes.isValid, isTrue);
      expect(negRes.satang, -15000);
      expect(negRes.isNegativeOrZero, isTrue);
    });

    test('handles trailing operator gracefully in live preview', () {
      expect(AmountExpressionEvaluator.evaluate('450+').isValid, isFalse);
      final preview = AmountExpressionEvaluator.evaluateForPreview('450+');
      expect(preview.isValid, isTrue);
      expect(preview.satang, 45000);
      expect(preview.formattedAmount, '450');

      final preview2 = AmountExpressionEvaluator.evaluateForPreview('450+120×');
      expect(preview2.isValid, isTrue);
      expect(preview2.satang, 57000);
    });

    test('appendOperator and applyQuickDivideByTwo behave cleanly', () {
      expect(AmountExpressionEvaluator.appendOperator('', '+'), '');
      expect(AmountExpressionEvaluator.appendOperator('450', '+'), '450+');
      expect(AmountExpressionEvaluator.appendOperator('450+', '×'), '450×');
      expect(AmountExpressionEvaluator.appendOperator('450.', '-'), '450−');

      expect(AmountExpressionEvaluator.applyQuickDivideByTwo(''), '');
      expect(AmountExpressionEvaluator.applyQuickDivideByTwo('840'), '840÷2');
      expect(AmountExpressionEvaluator.applyQuickDivideByTwo('840+60'), '900÷2');
      expect(AmountExpressionEvaluator.applyQuickDivideByTwo('840÷2'), '420÷2');

      expect(AmountExpressionEvaluator.applyEquals('1,200+350×2'), '1,900');
    });
  });

  group('AmountExpressionInputFormatter', () {
    const formatter = AmountExpressionInputFormatter(maxDecimalDigits: 2);

    TextEditingValue applyEdit(String oldText, String newText, [int? cursorOffset]) {
      return formatter.formatEditUpdate(
        TextEditingValue(
          text: oldText,
          selection: TextSelection.collapsed(offset: oldText.length),
        ),
        TextEditingValue(
          text: newText,
          selection: TextSelection.collapsed(offset: cursorOffset ?? newText.length),
        ),
      );
    }

    test('formats plain numbers and arithmetic expressions with commas and pretty operators', () {
      expect(applyEdit('', '1234567.5').text, '1,234,567.5');
      expect(applyEdit('', '1200+350*2').text, '1,200+350×2');
      expect(applyEdit('', '840/2-100').text, '840÷2−100');
    });

    test('replaces consecutive operators and ignores invalid leading operators', () {
      expect(applyEdit('', '+').text, '');
      expect(applyEdit('450+', '450+*').text, '450×');
      expect(applyEdit('12.34', '12.345').text, '12.34');
      expect(applyEdit('12.34+', '12.34+5.678').text, '12.34+5.67');
    });

    test('preserves cursor position during mid-expression edit', () {
      // "1,200+350" -> insert '0' after "1,200" (index 5 -> "1,2000+350", cursor 6)
      final res = applyEdit('1,200+350', '1,2000+350', 6);
      expect(res.text, '12,000+350');
      expect(res.selection.baseOffset, 6);
    });
  });
}
