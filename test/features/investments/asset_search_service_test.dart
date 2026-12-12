import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/features/investments/data/asset_search_service.dart';
import 'package:myfinance/features/investments/domain/market_price_config.dart';

void main() {
  group('AssetSearchService', () {
    test('parseYahooSearchJson maps Thai SET (.BK), US stocks, and ETFs accurately', () {
      final json = {
        'quotes': [
          {
            'symbol': 'BDMS.BK',
            'shortname': 'BANGKOK DUSIT MEDICAL',
            'quoteType': 'EQUITY',
            'exchange': 'SET',
          },
          {
            'symbol': 'VOO',
            'longname': 'Vanguard S&P 500 ETF',
            'quoteType': 'ETF',
            'exchange': 'PCX',
          },
          {
            'symbol': 'NVDA',
            'shortname': 'NVIDIA Corporation',
            'quoteType': 'EQUITY',
            'exchange': 'NMS',
          },
          {
            'symbol': 'EURUSD=X',
            'quoteType': 'CURRENCY', // Should be filtered out
          },
        ],
      };

      final parsed = AssetSearchService.parseYahooSearchJson(json);
      expect(parsed.length, 3);

      // Thai stock .BK stripped for display, preserved for Yahoo sync
      expect(parsed[0].symbol, 'BDMS');
      expect(parsed[0].assetType, 'thai_stock');
      expect(parsed[0].market, 'SET');
      expect(parsed[0].currencyCode, 'THB');
      expect(parsed[0].priceSyncMode, PriceSyncMode.yahoo);
      expect(parsed[0].priceSyncSymbol, 'BDMS.BK');
      expect(parsed[0].iconKey, 'ticker:BDMS');

      // US ETF
      expect(parsed[1].symbol, 'VOO');
      expect(parsed[1].assetType, 'etf');
      expect(parsed[1].currencyCode, 'USD');
      expect(parsed[1].iconKey, 'ticker:VOO');

      // US Stock
      expect(parsed[2].symbol, 'NVDA');
      expect(parsed[2].assetType, 'foreign_stock');
      expect(parsed[2].currencyCode, 'USD');
    });

    test('parseCoinGeckoSearchJson maps crypto coins with official logo URL', () {
      final json = {
        'coins': [
          {
            'id': 'bitcoin',
            'name': 'Bitcoin',
            'symbol': 'btc',
            'large': 'https://assets.coingecko.com/coins/images/1/large/bitcoin.png',
          },
          {
            'id': 'ethereum',
            'name': 'Ethereum',
            'symbol': 'eth',
            'thumb': 'https://assets.coingecko.com/coins/images/279/thumb/ethereum.png',
          },
        ],
      };

      final parsed = AssetSearchService.parseCoinGeckoSearchJson(json);
      expect(parsed.length, 2);

      expect(parsed[0].symbol, 'BTC');
      expect(parsed[0].displayName, 'Bitcoin');
      expect(parsed[0].assetType, 'crypto');
      expect(parsed[0].currencyCode, 'USD');
      expect(parsed[0].priceSyncMode, PriceSyncMode.binance);
      expect(parsed[0].priceSyncSymbol, 'BTCUSDT');
      expect(
        parsed[0].iconKey,
        'logo:BTC|https://assets.coingecko.com/coins/images/1/large/bitcoin.png',
      );
    });

    test('popularPresets search finds Thai gold, Thai stocks, US ETFs, and crypto offline', () {
      expect(AssetSearchService.searchPresets('BDMS').first.symbol, 'BDMS');
      expect(AssetSearchService.searchPresets('ทอง').length, 2);
      expect(AssetSearchService.searchPresets('VOO').first.assetType, 'etf');
      expect(AssetSearchService.searchPresets('BTC').first.assetType, 'crypto');
    });
  });
}
