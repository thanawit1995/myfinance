import 'dart:convert';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:myfinance/features/investments/data/market_price_service.dart';

void main() {
  group('MarketPriceService', () {
    test('fetchUsdThbRate uses Frankfurter primary and falls back to open.er-api', () async {
      final primaryClient = MockClient((request) async {
        expect(request.url.host, 'api.frankfurter.app');
        return http.Response(
          jsonEncode({
            'amount': 1.0,
            'base': 'USD',
            'date': '2026-12-02',
            'rates': {'THB': 34.055},
          }),
          200,
        );
      });

      final servicePrimary = MarketPriceService(
        httpClient: primaryClient,
        isWebOverride: false,
      );
      final fx1 = await servicePrimary.fetchUsdThbRate();
      expect(fx1.rate, Decimal.parse('34.055'));
      expect(fx1.sourceName, 'Frankfurter (ECB)');

      // Fallback scenario when Frankfurter returns 500
      final fallbackClient = MockClient((request) async {
        if (request.url.host == 'api.frankfurter.app') {
          return http.Response('Server Error', 500);
        }
        expect(request.url.host, 'open.er-api.com');
        return http.Response(
          jsonEncode({
            'result': 'success',
            'rates': {'THB': 34.038058},
          }),
          200,
        );
      });

      final serviceFallback = MarketPriceService(
        httpClient: fallbackClient,
        isWebOverride: false,
      );
      final fx2 = await serviceFallback.fetchUsdThbRate();
      expect(fx2.rate, Decimal.parse('34.038058'));
      expect(fx2.sourceName, 'ExchangeRate-API');
    });

    test('fetchYahooPrice parses native US & Thai stocks with User-Agent header', () async {
      final client = MockClient((request) async {
        expect(request.headers['User-Agent'], isNotNull);
        if (request.url.path.endsWith('/NVDA')) {
          return http.Response(
            jsonEncode({
              'chart': {
                'result': [
                  {
                    'meta': {
                      'symbol': 'NVDA',
                      'currency': 'USD',
                      'regularMarketPrice': 151.72,
                      'regularMarketTime': 1796245200,
                    },
                  },
                ],
              },
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'chart': {
              'result': [
                {
                  'meta': {
                    'symbol': 'PTT.BK',
                    'currency': 'THB',
                    'regularMarketPrice': 38.1,
                  },
                },
              ],
            },
          }),
          200,
        );
      });

      final service = MarketPriceService(httpClient: client, isWebOverride: false);
      final nvda = await service.fetchYahooPrice('NVDA');
      expect(nvda.price, Decimal.parse('151.72'));
      expect(nvda.currencyCode, 'USD');

      final ptt = await service.fetchYahooPrice('PTT.BK');
      expect(ptt.price, Decimal.parse('38.1'));
      expect(ptt.currencyCode, 'THB');
    });

    test('fetchYahooPrice on Web uses Supabase proxy and throws WebProxyUnavailableException on 404', () async {
      final okWebClient = MockClient((request) async {
        expect(request.url.toString(), 'https://demo.supabase.co/functions/v1/market-price-proxy');
        expect(request.method, 'POST');
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['symbols'], ['NVDA']);
        return http.Response(
          jsonEncode({
            'quotes': {
              'NVDA': {'price': 152.25, 'currency': 'USD', 'marketTime': 1796245200},
            },
            'errors': {},
          }),
          200,
        );
      });

      final okWebService = MarketPriceService(
        httpClient: okWebClient,
        isWebOverride: true,
        supabaseProjectUrl: 'https://demo.supabase.co',
        supabaseAnonKey: 'anon-key',
      );
      final webQuote = await okWebService.fetchYahooPrice('NVDA');
      expect(webQuote.price, Decimal.parse('152.25'));
      expect(webQuote.sourceName, 'Yahoo Finance (Proxy)');

      final missingProxyClient = MockClient((_) async => http.Response('Not Found', 404));
      final missingProxyService = MarketPriceService(
        httpClient: missingProxyClient,
        isWebOverride: true,
        supabaseProjectUrl: 'https://demo.supabase.co',
        supabaseAnonKey: 'anon-key',
      );
      await expectLater(
        () => missingProxyService.fetchYahooPrice('NVDA'),
        throwsA(isA<WebProxyUnavailableException>()),
      );
    });

    test('fetchGoldSpotUsd uses Gold-API and falls back to Yahoo GC=F', () async {
      final client = MockClient((request) async {
        if (request.url.host == 'api.gold-api.com') {
          return http.Response('Down', 503);
        }
        expect(request.url.path, contains('GC%3DF'));
        return http.Response(
          jsonEncode({
            'chart': {
              'result': [
                {
                  'meta': {'symbol': 'GC=F', 'currency': 'USD', 'regularMarketPrice': 3668.0},
                },
              ],
            },
          }),
          200,
        );
      });

      final service = MarketPriceService(httpClient: client, isWebOverride: false);
      final gold = await service.fetchGoldSpotUsd();
      expect(gold.price, Decimal.parse('3668.0'));
      expect(gold.currencyCode, 'USD');
    });

    test('fetchThaiGold965 strips commas and falls back when primary fails', () async {
      final primaryClient = MockClient((request) async {
        expect(request.url.host, 'api.chnwt.dev');
        return http.Response(
          jsonEncode({
            'status': 'success',
            'response': {
              'price': {
                'gold_bar': {'buy': '58,300.00', 'sell': '58,500.00'},
              },
            },
          }),
          200,
        );
      });

      final primaryService = MarketPriceService(httpClient: primaryClient, isWebOverride: false);
      final gold1 = await primaryService.fetchThaiGold965();
      expect(gold1.price, Decimal.parse('58300.00'));
      expect(gold1.currencyCode, 'THB');

      final fallbackClient = MockClient((request) async {
        if (request.url.host == 'api.chnwt.dev') {
          return http.Response('Error', 500);
        }
        return http.Response(
          jsonEncode({
            'ok': true,
            'association': {
              'bar_965': {'buy': 58250, 'sell': 58450},
            },
          }),
          200,
        );
      });

      final fallbackService = MarketPriceService(httpClient: fallbackClient, isWebOverride: false);
      final gold2 = await fallbackService.fetchThaiGold965();
      expect(gold2.price, Decimal.parse('58250'));
    });

    test('fetchBinanceCrypto parses exact Decimal and respects cache TTL & forceRefresh', () async {
      int hitCount = 0;
      var currentTime = DateTime(2026, 12, 3, 10, 0, 0);

      final client = MockClient((request) async {
        hitCount++;
        expect(request.url.host, 'data-api.binance.vision');
        return http.Response(
          jsonEncode({'symbol': 'BTCUSDT', 'price': '59241.77000000'}),
          200,
        );
      });

      final service = MarketPriceService(
        httpClient: client,
        isWebOverride: false,
        cacheTtl: const Duration(minutes: 5),
        clock: () => currentTime,
      );

      final q1 = await service.fetchBinanceCrypto('BTCUSDT');
      expect(q1.price, Decimal.parse('59241.77000000'));
      expect(hitCount, 1);

      // Within 5-minute TTL -> served from cache
      currentTime = currentTime.add(const Duration(minutes: 2));
      await service.fetchBinanceCrypto('BTCUSDT');
      expect(hitCount, 1);

      // forceRefresh bypasses cache
      await service.fetchBinanceCrypto('BTCUSDT', forceRefresh: true);
      expect(hitCount, 2);
    });

    test('fetchThaiMutualFundNav matches Finnomena funds and caches directory for 1 hour', () async {
      int listCalls = 0;
      final client = MockClient((request) async {
        if (request.url.path == '/fn3/api/fund/public/list') {
          listCalls++;
          return http.Response(
            jsonEncode([
              {'id': 'F000000RIA', 'short_code': 'K-SET50'},
              {'id': 'F000015150', 'short_code': 'PRINCIPAL iPROPEN-SSF'},
              {'id': 'F000015520', 'short_code': 'KF-QUALITYSSF'},
            ]),
            200,
          );
        }
        if (request.url.path == '/fn3/api/fund/v2/public/funds/F000000RIA/latest') {
          return http.Response(
            jsonEncode({
              'status': true,
              'data': {'fund_id': 'F000000RIA', 'value': 39.3952, 'date': '2026-12-02T00:00:00Z'},
            }),
            200,
          );
        }
        if (request.url.path == '/fn3/api/fund/v2/public/funds/F000015150/latest') {
          return http.Response(
            jsonEncode({
              'status': true,
              'data': {'fund_id': 'F000015150', 'value': 9.1523, 'date': '2026-12-02T00:00:00Z'},
            }),
            200,
          );
        }
        if (request.url.path == '/fn3/api/fund/v2/public/funds/F000015520/latest') {
          return http.Response(
            jsonEncode({
              'status': true,
              'data': {'fund_id': 'F000015520', 'value': 11.0185, 'date': '2026-12-02T00:00:00Z'},
            }),
            200,
          );
        }
        return http.Response('Not Found', 404);
      });

      final service = MarketPriceService(httpClient: client, isWebOverride: false);

      final kset = await service.fetchThaiMutualFundNav('K-SET50');
      expect(kset.price, Decimal.parse('39.3952'));
      expect(kset.currencyCode, 'THB');
      expect(kset.sourceName, 'Finnomena (NAV)');

      // Whitespace and case variations still match and reuse the 1-hour directory cache
      final ipropen = await service.fetchThaiMutualFundNav('principal  ipropen-ssf');
      expect(ipropen.price, Decimal.parse('9.1523'));

      // Hyphen-insensitive match
      final kf = await service.fetchThaiMutualFundNav('KFQUALITYSSF');
      expect(kf.price, Decimal.parse('11.0185'));
      expect(listCalls, 1);

      await expectLater(
        () => service.fetchThaiMutualFundNav('UNKNOWN-FUND'),
        throwsA(isA<FundNotFoundException>()),
      );
    });

    test('fetchThaiMutualFundNav on Web handles proxy quotes, outdated proxy, and NOT_FOUND', () async {
      final okClient = MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['mutualFunds'], ['K-SET50']);
        return http.Response(
          jsonEncode({
            'quotes': {},
            'errors': {},
            'mutualFundQuotes': {
              'K-SET50': {
                'price': 39.3952,
                'currency': 'THB',
                'navDate': '2026-12-02T00:00:00Z',
                'sourceName': 'Finnomena (NAV)',
              },
            },
            'mutualFundErrors': {},
          }),
          200,
        );
      });
      final okService = MarketPriceService(
        httpClient: okClient,
        isWebOverride: true,
        supabaseProjectUrl: 'https://demo.supabase.co',
        supabaseAnonKey: 'anon',
      );
      final q = await okService.fetchThaiMutualFundNav('K-SET50');
      expect(q.price, Decimal.parse('39.3952'));

      // Phase A proxy returning 400 No valid symbols provided -> WebProxyUpdateRequiredException
      final outdatedClient = MockClient(
        (_) async => http.Response(jsonEncode({'error': 'No valid symbols provided'}), 400),
      );
      final outdatedService = MarketPriceService(
        httpClient: outdatedClient,
        isWebOverride: true,
        supabaseProjectUrl: 'https://demo.supabase.co',
        supabaseAnonKey: 'anon',
      );
      await expectLater(
        () => outdatedService.fetchThaiMutualFundNav('K-SET50'),
        throwsA(isA<WebProxyUpdateRequiredException>()),
      );

      // NOT_FOUND error -> FundNotFoundException
      final notFoundClient = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'quotes': {},
            'errors': {},
            'mutualFundQuotes': {},
            'mutualFundErrors': {'NO-SUCH-FUND': 'NOT_FOUND'},
          }),
          200,
        ),
      );
      final notFoundService = MarketPriceService(
        httpClient: notFoundClient,
        isWebOverride: true,
        supabaseProjectUrl: 'https://demo.supabase.co',
        supabaseAnonKey: 'anon',
      );
      await expectLater(
        () => notFoundService.fetchThaiMutualFundNav('NO-SUCH-FUND'),
        throwsA(isA<FundNotFoundException>()),
      );
    });
  });
}
