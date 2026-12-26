/// Integer-satang withholding tax (WHT) calculator.
/// Avoids floating-point arithmetic per project money rules.
class WhtCalculator {
  WhtCalculator._();

  /// Standard Thai withholding tax quick-select rates.
  static const List<int> defaultRatePercents = [5, 7, 10];

  /// Quick-select rates for foreign investment income (adds 15% W-8BEN).
  static const List<int> foreignDividendRatePercents = [5, 7, 10, 15];

  /// Computes withholding tax in integer satang using half-up rounding:
  /// `floor((baseSatang * ratePercent + 50) / 100)`.
  static int computeWhtSatang({
    required int baseSatang,
    required int ratePercent,
  }) {
    if (baseSatang <= 0 || ratePercent <= 0) return 0;
    return ((baseSatang * ratePercent) + 50) ~/ 100;
  }

  /// Computes net amount credited after subtracting withholding tax.
  /// Always clamped to `[0, grossSatang]` when `grossSatang >= 0`.
  static int computeNetSatang({
    required int grossSatang,
    required int whtSatang,
  }) {
    if (grossSatang <= 0) return 0;
    final clampedWht = whtSatang < 0 ? 0 : whtSatang;
    return (grossSatang - clampedWht).clamp(0, grossSatang);
  }

  /// Returns the matching rate percentage if [whtSatang] equals the rounded
  /// withholding tax for [baseSatang] at one of [rates], otherwise `null`.
  static int? detectMatchedRatePercent({
    required int baseSatang,
    required int whtSatang,
    List<int> rates = defaultRatePercents,
  }) {
    if (baseSatang <= 0 || whtSatang <= 0) return null;
    for (final rate in rates) {
      if (computeWhtSatang(baseSatang: baseSatang, ratePercent: rate) == whtSatang) {
        return rate;
      }
    }
    return null;
  }
}
