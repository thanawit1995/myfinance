import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/features/investments/domain/market_price_config.dart';

Asset _makeAsset({
  String id = 'asset-1',
  required String symbol,
  required String assetType,
  required String currencyCode,
  String? extraDetailsJson,
}) {
  final now = DateTime(2026, 12, 3);
  return Asset(
    id: id,
    symbol: symbol,
    name: symbol,
    assetType: assetType,
    currencyCode: currencyCode,
    defaultAccountId: 'acc-1',
    extraDetailsJson: extraDetailsJson,
    createdAt: now,
    updatedAt: now,
  );
}

void main() {
  group('resolveAssetPriceSource', () {
    test('resolves thai_stock to Yahoo with .BK suffix', () {
      final ptt = _makeAsset(symbol: 'ptt', assetType: 'thai_stock', currencyCode: 'THB');
      final res1 = resolveAssetPriceSource(ptt);
      expect(res1.provider, ResolvedPriceProvider.yahoo);
      expect(res1.querySymbol, 'PTT.BK');
      expect(res1.expectedCurrency, 'THB');

      final advanc = _makeAsset(symbol: 'ADVANC.BK', assetType: 'thai_stock', currencyCode: 'THB');
      final res2 = resolveAssetPriceSource(advanc);
      expect(res2.provider, ResolvedPriceProvider.yahoo);
      expect(res2.querySymbol, 'ADVANC.BK');
    });

    test('resolves foreign_stock and etf to Yahoo directly', () {
      final nvda = _makeAsset(symbol: 'NVDA', assetType: 'foreign_stock', currencyCode: 'USD');
      final jepq = _makeAsset(symbol: 'JEPQ', assetType: 'etf', currencyCode: 'USD');
      expect(resolveAssetPriceSource(nvda).provider, ResolvedPriceProvider.yahoo);
      expect(resolveAssetPriceSource(nvda).querySymbol, 'NVDA');
      expect(resolveAssetPriceSource(jepq).provider, ResolvedPriceProvider.yahoo);
      expect(resolveAssetPriceSource(jepq).querySymbol, 'JEPQ');
    });

    test('resolves USD gold and MST-GOLD 99.99% to goldSpotUsd, THB gold to goldTh965', () {
      final mstGold = _makeAsset(symbol: 'MST-GOLD 99.99%', assetType: 'gold', currencyCode: 'USD');
      final resUsd = resolveAssetPriceSource(mstGold);
      expect(resUsd.provider, ResolvedPriceProvider.goldSpotUsd);
      expect(resUsd.querySymbol, 'XAU');
      expect(resUsd.expectedCurrency, 'USD');

      final thGold = _makeAsset(symbol: 'ทองคำแท่ง 96.5%', assetType: 'gold', currencyCode: 'THB');
      final resThb = resolveAssetPriceSource(thGold);
      expect(resThb.provider, ResolvedPriceProvider.goldTh965);
      expect(resThb.querySymbol, 'TH_GOLD_965');
      expect(resThb.expectedCurrency, 'THB');
    });

    test('resolves crypto symbols to normalized Binance USDT pairs', () {
      final btc = _makeAsset(symbol: 'BTC', assetType: 'crypto', currencyCode: 'USD');
      final eth = _makeAsset(symbol: 'ETH-USD', assetType: 'crypto', currencyCode: 'USD');
      final sol = _makeAsset(symbol: 'SOLUSDT', assetType: 'crypto', currencyCode: 'USD');

      expect(resolveAssetPriceSource(btc).provider, ResolvedPriceProvider.binance);
      expect(resolveAssetPriceSource(btc).querySymbol, 'BTCUSDT');
      expect(resolveAssetPriceSource(eth).querySymbol, 'ETHUSDT');
      expect(resolveAssetPriceSource(sol).querySymbol, 'SOLUSDT');
    });

    test('resolves Thai mutual_fund to thaiMutualFund and GPF to unsupportedGpf', () {
      final kSet50 = _makeAsset(symbol: 'K-SET50', assetType: 'mutual_fund', currencyCode: 'THB');
      final ipropen = _makeAsset(symbol: 'PRINCIPAL  iPROPEN-SSF ', assetType: 'mutual_fund', currencyCode: 'THB');
      final gpf = _makeAsset(symbol: 'GPF', assetType: 'mutual_fund', currencyCode: 'THB');
      final gpfThai = _makeAsset(symbol: 'กบข.', assetType: 'mutual_fund', currencyCode: 'THB');
      final bond = _makeAsset(symbol: 'BOND-2030', assetType: 'bond', currencyCode: 'THB');

      final resFund = resolveAssetPriceSource(kSet50);
      expect(resFund.provider, ResolvedPriceProvider.thaiMutualFund);
      expect(resFund.querySymbol, 'K-SET50');
      expect(resFund.expectedCurrency, 'THB');

      expect(resolveAssetPriceSource(ipropen).provider, ResolvedPriceProvider.thaiMutualFund);
      expect(resolveAssetPriceSource(ipropen).querySymbol, 'PRINCIPAL IPROPEN-SSF');

      expect(resolveAssetPriceSource(gpf).provider, ResolvedPriceProvider.unsupportedGpf);
      expect(resolveAssetPriceSource(gpfThai).provider, ResolvedPriceProvider.unsupportedGpf);
      expect(resolveAssetPriceSource(bond).provider, ResolvedPriceProvider.unsupportedBond);
    });

    test('honors explicit manual mode, thaiMutualFund custom symbol, and custom Yahoo ticker overrides', () {
      final manualAsset = _makeAsset(
        symbol: 'NVDA',
        assetType: 'foreign_stock',
        currencyCode: 'USD',
        extraDetailsJson: jsonEncode({'priceSyncMode': 'manual'}),
      );
      expect(resolveAssetPriceSource(manualAsset).provider, ResolvedPriceProvider.manual);

      final customFund = _makeAsset(
        symbol: 'KFGBRANSSF',
        assetType: 'mutual_fund',
        currencyCode: 'THB',
        extraDetailsJson: jsonEncode({
          'priceSyncMode': 'thai_mutual_fund',
          'priceSyncSymbol': 'KF-QUALITYSSF',
        }),
      );
      final resolvedFund = resolveAssetPriceSource(customFund);
      expect(resolvedFund.provider, ResolvedPriceProvider.thaiMutualFund);
      expect(resolvedFund.querySymbol, 'KF-QUALITYSSF');

      final customYahoo = _makeAsset(
        symbol: 'MY-ETF',
        assetType: 'mutual_fund',
        currencyCode: 'USD',
        extraDetailsJson: jsonEncode({
          'priceSyncMode': 'yahoo',
          'priceSyncSymbol': 'qqqm',
        }),
      );
      final resolved = resolveAssetPriceSource(customYahoo);
      expect(resolved.provider, ResolvedPriceProvider.yahoo);
      expect(resolved.querySymbol, 'QQQM');
    });
  });

  group('AssetPriceSyncConfig.mergeIntoExtraDetailsJson', () {
    test('preserves existing bond metadata when merging price sync config', () {
      final existing = jsonEncode({
        'couponRate': '3.5',
        'maturityDate': '2030-01-01T00:00:00.000',
        'frequency': 'semi_annually',
      });

      final merged = AssetPriceSyncConfig.mergeIntoExtraDetailsJson(
        existing,
        const AssetPriceSyncConfig(mode: PriceSyncMode.manual, customSymbol: null),
      );
      expect(merged, isNotNull);
      final decoded = jsonDecode(merged!) as Map<String, dynamic>;
      expect(decoded['couponRate'], '3.5');
      expect(decoded['frequency'], 'semi_annually');
      expect(decoded['priceSyncMode'], 'manual');

      // Switching back to auto clears priceSyncMode while preserving bond fields
      final reverted = AssetPriceSyncConfig.mergeIntoExtraDetailsJson(
        merged,
        const AssetPriceSyncConfig(mode: PriceSyncMode.auto),
      );
      final revertedMap = jsonDecode(reverted!) as Map<String, dynamic>;
      expect(revertedMap.containsKey('priceSyncMode'), isFalse);
      expect(revertedMap['couponRate'], '3.5');
    });

    test('returns null when config is default auto with no other keys', () {
      final merged = AssetPriceSyncConfig.mergeIntoExtraDetailsJson(
        null,
        const AssetPriceSyncConfig(mode: PriceSyncMode.auto, customSymbol: '  '),
      );
      expect(merged, isNull);
    });
  });
}
