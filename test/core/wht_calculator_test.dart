import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/core/money/wht_calculator.dart';

void main() {
  group('WhtCalculator', () {
    test('computes exact integer satang WHT for 5%, 7%, 10%, and 15%', () {
      const base = 1000000; // 10,000.00 THB
      expect(WhtCalculator.computeWhtSatang(baseSatang: base, ratePercent: 5), 50000);
      expect(WhtCalculator.computeWhtSatang(baseSatang: base, ratePercent: 7), 70000);
      expect(WhtCalculator.computeWhtSatang(baseSatang: base, ratePercent: 10), 100000);
      expect(WhtCalculator.computeWhtSatang(baseSatang: base, ratePercent: 15), 150000);
    });

    test('uses half-up rounding on odd satang values', () {
      // 333 * 7 = 2331 -> (2331 + 50) ~/ 100 = 23
      expect(WhtCalculator.computeWhtSatang(baseSatang: 333, ratePercent: 7), 23);
      // 150 * 5 = 750 -> (750 + 50) ~/ 100 = 8 (half-up from 7.5)
      expect(WhtCalculator.computeWhtSatang(baseSatang: 150, ratePercent: 5), 8);
      // 105 * 10 = 1050 -> (1050 + 50) ~/ 100 = 11 (half-up from 10.5)
      expect(WhtCalculator.computeWhtSatang(baseSatang: 105, ratePercent: 10), 11);
    });

    test('returns 0 for non-positive base or rate', () {
      expect(WhtCalculator.computeWhtSatang(baseSatang: 0, ratePercent: 5), 0);
      expect(WhtCalculator.computeWhtSatang(baseSatang: -1000, ratePercent: 5), 0);
      expect(WhtCalculator.computeWhtSatang(baseSatang: 10000, ratePercent: 0), 0);
      expect(WhtCalculator.computeWhtSatang(baseSatang: 10000, ratePercent: -7), 0);
    });

    test('computeNetSatang clamps safely within [0, gross]', () {
      expect(WhtCalculator.computeNetSatang(grossSatang: 1000000, whtSatang: 50000), 950000);
      expect(WhtCalculator.computeNetSatang(grossSatang: 1000000, whtSatang: 0), 1000000);
      expect(WhtCalculator.computeNetSatang(grossSatang: 1000000, whtSatang: -100), 1000000);
      expect(WhtCalculator.computeNetSatang(grossSatang: 1000000, whtSatang: 2000000), 0);
      expect(WhtCalculator.computeNetSatang(grossSatang: 0, whtSatang: 100), 0);
    });

    test('detectMatchedRatePercent matches exact rounded rates only', () {
      expect(
        WhtCalculator.detectMatchedRatePercent(baseSatang: 1000000, whtSatang: 50000),
        5,
      );
      expect(
        WhtCalculator.detectMatchedRatePercent(baseSatang: 1000000, whtSatang: 70000),
        7,
      );
      expect(
        WhtCalculator.detectMatchedRatePercent(baseSatang: 1000000, whtSatang: 100000),
        10,
      );
      expect(
        WhtCalculator.detectMatchedRatePercent(
          baseSatang: 1000000,
          whtSatang: 150000,
          rates: WhtCalculator.foreignDividendRatePercents,
        ),
        15,
      );
      expect(
        WhtCalculator.detectMatchedRatePercent(baseSatang: 1000000, whtSatang: 30000),
        isNull,
      );
      expect(
        WhtCalculator.detectMatchedRatePercent(baseSatang: 0, whtSatang: 0),
        isNull,
      );
    });
  });
}
