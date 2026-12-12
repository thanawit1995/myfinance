import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/features/investments/data/asset_search_service.dart';
import 'package:myfinance/features/investments/domain/market_price_config.dart';

void main() {
  group('AssetSearchService', () {
    test('parseYahooSearchJson maps Thai SET (.BK), US stocks, ETFs & builds real logo URLs', () {
      final json = {
        'quotes': [
          {
            'symbol': 'BDMS.BK',
            'shortname': 'BANGKOK DUSIT MEDICAL',
            'quoteType': 'EQUITY',
            'exchange': 'SET',
          },
          {
            'symbol': 'PTT.BK',
            'shortname': 'PTT PUBLIC COMPANY',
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
      expect(parsed.length, 4);

      // Curated square logo override prevents stretched BDMS logo
      expect(parsed[0].symbol, 'BDMS');
      expect(parsed[0].assetType, 'thai_stock');
      expect(parsed[0].market, 'SET');
      expect(parsed[0].currencyCode, 'THB');
      expect(parsed[0].priceSyncMode, PriceSyncMode.yahoo);
      expect(parsed[0].priceSyncSymbol, 'BDMS.BK');
      expect(
        parsed[0].iconKey,
        'logo:BDMS|https://www.google.com/s2/favicons?domain=bdms.co.th&sz=128',
      );

      // Standard Thai stock .BK falls back to Parqet logo
      expect(parsed[1].symbol, 'PTT');
      expect(parsed[1].priceSyncSymbol, 'PTT.BK');
      expect(
        parsed[1].iconKey,
        'logo:PTT|https://assets.parqet.com/logos/symbol/PTT.BK?format=png',
      );

      // US ETF
      expect(parsed[2].symbol, 'VOO');
      expect(parsed[2].assetType, 'etf');
      expect(parsed[2].currencyCode, 'USD');
      expect(
        parsed[2].iconKey,
        'logo:VOO|https://assets.parqet.com/logos/symbol/VOO?format=png',
      );

      // US Stock
      expect(parsed[3].symbol, 'NVDA');
      expect(parsed[3].assetType, 'foreign_stock');
      expect(parsed[3].currencyCode, 'USD');
      expect(
        parsed[3].iconKey,
        'logo:NVDA|https://assets.parqet.com/logos/symbol/NVDA?format=png',
      );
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

    test('searchPresets filters cleanly by assetTypeFilter', () {
      final thaiOnly = AssetSearchService.searchPresets('', assetTypeFilter: 'thai_stock');
      expect(thaiOnly, isNotEmpty);
      expect(thaiOnly.every((e) => e.assetType == 'thai_stock'), isTrue);
      expect(thaiOnly.any((e) => e.symbol == 'BDMS'), isTrue);

      final etfOnly = AssetSearchService.searchPresets('', assetTypeFilter: 'etf');
      expect(etfOnly, isNotEmpty);
      expect(etfOnly.every((e) => e.assetType == 'etf'), isTrue);

      final cryptoOnly = AssetSearchService.searchPresets('', assetTypeFilter: 'crypto');
      expect(cryptoOnly.every((e) => e.assetType == 'crypto'), isTrue);

      expect(AssetSearchService.searchPresets('ทอง', assetTypeFilter: 'gold').length, 2);
      expect(AssetSearchService.searchPresets('BDMS', assetTypeFilter: 'etf'), isEmpty);
    });
  });
}
