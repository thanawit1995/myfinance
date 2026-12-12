import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/core/catalog/bank_catalog.dart';

void main() {
  group('BankCatalog', () {
    test('contains non-empty unique presets covering major Thai banks, cards & brokers', () {
      expect(BankCatalog.all.length, greaterThanOrEqualTo(20));

      final ids = BankCatalog.all.map((b) => b.id).toSet();
      expect(ids.length, BankCatalog.all.length);

      for (final bank in BankCatalog.all) {
        expect(bank.id, isNotEmpty);
        expect(bank.shortCode, isNotEmpty);
        expect(bank.nameTh, isNotEmpty);
        expect(bank.nameEn, isNotEmpty);
      }
    });

    test('assigns valid https logo URLs to major Thai banks & brokers', () {
      for (final id in ['kbank', 'scb', 'bbl', 'ktb', 'bay', 'ttb', 'gsb', 'dime', 'bitkub', 'ktc']) {
        final bank = BankCatalog.findById(id);
        expect(bank, isNotNull, reason: 'Missing $id');
        expect(bank!.logoUrl, isNotNull, reason: 'Missing logoUrl for $id');
        expect(bank.logoUrl!.startsWith('https://'), isTrue, reason: 'Invalid URL for $id');
      }
    });

    test('findById and iconKey resolve preset accurately', () {
      final scb = BankCatalog.findById('SCB');
      expect(scb, isNotNull);
      expect(scb!.shortCode, 'SCB');
      expect(BankCatalog.iconKey(scb.id), 'bank:scb');

      final dime = BankCatalog.findById('dime');
      expect(dime, isNotNull);
      expect(dime!.defaultAccountType, 'fcd');
      expect(dime.defaultCurrency, 'USD');

      final ktc = BankCatalog.findById('ktc');
      expect(ktc, isNotNull);
      expect(ktc!.defaultAccountType, 'credit_card');
    });

    test('search matches Thai, English, shortCode, and keywords', () {
      expect(BankCatalog.search('กสิกร').any((b) => b.id == 'kbank'), isTrue);
      expect(BankCatalog.search('kplus').any((b) => b.id == 'kbank'), isTrue);
      expect(BankCatalog.search('Dime').any((b) => b.id == 'dime'), isTrue);
      expect(BankCatalog.search('bitkub').any((b) => b.id == 'bitkub'), isTrue);
      expect(BankCatalog.search('').length, BankCatalog.all.length);
    });
  });
}
