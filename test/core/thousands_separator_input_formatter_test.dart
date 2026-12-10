import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/core/money/money.dart';
import 'package:myfinance/core/widgets/thousands_separator_input_formatter.dart';

void main() {
  const formatter = ThousandsSeparatorInputFormatter(maxDecimalDigits: 2);

  TextEditingValue applyEdit(String oldText, String newText, [int? cursorOffset]) {
    final oldVal = TextEditingValue(
      text: oldText,
      selection: TextSelection.collapsed(offset: oldText.length),
    );
    final newVal = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: cursorOffset ?? newText.length),
    );
    return formatter.formatEditUpdate(oldVal, newVal);
  }

  group('ThousandsSeparatorInputFormatter Tests', () {
    test('formats 3, 6, and 9+ digit integer and decimal numbers accurately', () {
      expect(ThousandsSeparatorInputFormatter.formatRaw('999'), '999');
      expect(ThousandsSeparatorInputFormatter.formatRaw('1000'), '1,000');
      expect(ThousandsSeparatorInputFormatter.formatRaw('123456'), '123,456');
      expect(ThousandsSeparatorInputFormatter.formatRaw('1234567'), '1,234,567');
      expect(ThousandsSeparatorInputFormatter.formatRaw('123456789'), '123,456,789');
      expect(
        ThousandsSeparatorInputFormatter.formatRaw('123456789.50'),
        '123,456,789.50',
      );
    });

    test('limits decimals to maxDecimalDigits and normalizes leading dot', () {
      expect(applyEdit('', '.').text, '0.');
      expect(applyEdit('0.', '0.5').text, '0.5');
      expect(applyEdit('12.34', '12.345').text, '12.34');
      expect(applyEdit('1,234', '1,234a5').text, '12,345');
    });

    test('preserves cursor position cleanly when inserting in the middle', () {
      // "1,234" -> insert '5' right after "1," (index 2 -> "1,5234", cursor 3)
      final res = applyEdit('1,234', '1,5234', 3);
      expect(res.text, '15,234');
      // Non-comma prefix before cursor had '1' and '5' -> cursor right after '5'
      expect(res.selection.baseOffset, 2);
    });

    test('round-trips formatted strings back into exact integer satang via Money.tryParse', () {
      final formatted = applyEdit('', '987654321.75').text;
      expect(formatted, '987,654,321.75');
      final money = Money.tryParse(formatted);
      expect(money, isNotNull);
      expect(money!.inSatang, 98765432175);
    });
  });
}
