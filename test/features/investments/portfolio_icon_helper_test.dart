import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/features/investments/domain/portfolio_icon_helper.dart';

void main() {
  group('PortfolioIconHelper', () {
    test('encodes icon key with icon prefix', () {
      expect(
        PortfolioIconHelper.encodeIconKey('preset:scb'),
        equals('icon:preset:scb'),
      );
      expect(
        PortfolioIconHelper.encodeIconKey('trending_up'),
        equals('icon:trending_up'),
      );
    });

    test('returns null when encoding null or empty key', () {
      expect(PortfolioIconHelper.encodeIconKey(null), isNull);
      expect(PortfolioIconHelper.encodeIconKey(''), isNull);
    });

    test('extracts icon key from encoded string', () {
      expect(
        PortfolioIconHelper.extractIconKey('icon:preset:kbank'),
        equals('preset:kbank'),
      );
      expect(
        PortfolioIconHelper.extractIconKey('icon:account_balance'),
        equals('account_balance'),
      );
    });

    test('safely returns null for legacy hex color strings or empty values', () {
      expect(PortfolioIconHelper.extractIconKey('#FF5722'), isNull);
      expect(PortfolioIconHelper.extractIconKey('#1E88E5'), isNull);
      expect(PortfolioIconHelper.extractIconKey(''), isNull);
      expect(PortfolioIconHelper.extractIconKey('icon:'), isNull);
      expect(PortfolioIconHelper.extractIconKey(null), isNull);
    });
  });
}
