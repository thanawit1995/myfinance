import 'dart:convert';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';
import 'package:myfinance/features/investments/data/market_price_service.dart';
import 'package:myfinance/features/investments/data/market_price_sync_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late AppDatabase db;
  late String accountId;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(inMemoryConnection());
    final accs = await db.accountsDao.getActiveAccounts();
    accountId = accs.first.id;
  });

  tearDown(() async {
    await db.close();
  });

  test('Daily auto-sync fetches once per day across devices (Option A) and seeds previous reference prices', () async {
    final fakeNow = DateTime(2026, 12, 3, 9, 30);
    final prevMidnightMs = DateTime(2026, 12, 2, 0, 0).millisecondsSinceEpoch;
    int fetchCount = 0;

    final client = MockClient((request) async {
      fetchCount++;
      if (request.url.host == 'api.frankfurter.app') {
        return http.Response(
          jsonEncode({
            'amount': 1.0,
            'base': 'USD',
            'date': '2026-12-03',
            'rates': {'THB': '34.200000'},
          }),
          200,
        );
      }
      if (request.url.host == 'query1.finance.yahoo.com' && request.url.path.endsWith('/NVDA')) {
        return http.Response(
          jsonEncode({
            'chart': {
              'result': [
                {
                  'meta': {
                    'symbol': 'NVDA',
                    'currency': 'USD',
                    'regularMarketPrice': 142.50,
                    'chartPreviousClose': 138.10,
                  },
                },
              ],
            },
          }),
          200,
        );
      }
      if (request.url.host == 'data-api.binance.vision') {
        if (request.url.path == '/api/v3/ticker/price') {
          return http.Response(
            jsonEncode({'symbol': 'BTCUSDT', 'price': '96500.00'}),
            200,
          );
        }
        if (request.url.path == '/api/v3/klines') {
          return http.Response(
            jsonEncode([
              [prevMidnightMs - 3600000, '94800.00', '94900', '94700', '94850', '10'],
              [prevMidnightMs, '95000.00', '95200', '94900', '95100', '12'],
              [prevMidnightMs + 3600000, '95100.00', '95300', '95000', '95200', '11'],
            ]),
            200,
          );
        }
      }
      return http.Response('Not found', 404);
    });

    // Seed 2 assets with open lots: NVDA (Yahoo) and BTC (Binance crypto)
    await db.investmentsDao.createAsset(
      AssetsCompanion.insert(
        id: 'asset-nvda-1',
        symbol: 'NVDA',
        name: 'NVIDIA Corp',
        assetType: 'foreign_stock',
        currencyCode: 'USD',
        defaultAccountId: accountId,
        createdAt: fakeNow,
        updatedAt: fakeNow,
      ),
    );
    await db.investmentsDao.createAsset(
      AssetsCompanion.insert(
        id: 'asset-btc-1',
        symbol: 'BTC',
        name: 'Bitcoin',
        assetType: 'crypto',
        currencyCode: 'USD',
        defaultAccountId: accountId,
        createdAt: fakeNow,
        updatedAt: fakeNow,
      ),
    );

    await db.investmentsDao.recordBuyTrade(
      assetId: 'asset-nvda-1',
      accountId: accountId,
      tradeDate: DateTime(2026, 11, 1),
      quantity: Decimal.parse('2'),
      priceOriginalSatang: 12000,
      pricePerUnitOriginal: Decimal.parse('120'),
      currencyCode: 'USD',
      fxRate: Decimal.parse('34'),
      feeThbSatang: 0,
    );
    await db.investmentsDao.recordBuyTrade(
      assetId: 'asset-btc-1',
      accountId: accountId,
      tradeDate: DateTime(2026, 11, 1),
      quantity: Decimal.parse('0.1'),
      priceOriginalSatang: 8000000,
      pricePerUnitOriginal: Decimal.parse('80000'),
      currencyCode: 'USD',
      fxRate: Decimal.parse('34'),
      feeThbSatang: 0,
    );

    final service = MarketPriceService(
      httpClient: client,
      isWebOverride: false,
      clock: () => fakeNow,
    );
    final controller = MarketPriceSyncController(
      investmentsDao: db.investmentsDao,
      service: service,
      clock: () => fakeNow,
      yahooRequestDelay: Duration.zero,
    );

    // 1. First launch of the day -> fetches FX + Yahoo + Binance + klines & persists
    final ranFirst = await controller.syncOncePerDayIfNeeded();
    expect(ranFirst, isTrue);
    expect(fetchCount, greaterThan(0));

    // Verify PortfolioSummary exposes both current & previous close/00:00 unit prices
    final summary = await db.investmentsDao.getPortfolioSummary();
    final nvdaHolding = summary.holdings.firstWhere((h) => h.asset.symbol == 'NVDA');
    final btcHolding = summary.holdings.firstWhere((h) => h.asset.symbol == 'BTC');

    expect(nvdaHolding.currentPriceOriginal, Decimal.parse('142.5'));
    expect(nvdaHolding.previousPriceOriginal, Decimal.parse('138.1'));

    expect(btcHolding.currentPriceOriginal, Decimal.parse('96500'));
    expect(btcHolding.previousPriceOriginal, Decimal.parse('95000'));

    // 2. Second launch on the same day on the SAME device -> skips with 0 network calls
    final callsAfterFirst = fetchCount;
    final ranSecond = await controller.syncOncePerDayIfNeeded();
    expect(ranSecond, isFalse);
    expect(fetchCount, equals(callsAfterFirst));

    // 3. Simulated SECOND device (fresh SharedPreferences, DB already synced today's prices) -> Option A skips with 0 network calls!
    SharedPreferences.setMockInitialValues({});
    final freshPrefs = await SharedPreferences.getInstance();
    final ranSecondDevice = await controller.syncOncePerDayIfNeeded(prefs: freshPrefs);
    expect(ranSecondDevice, isFalse);
    expect(fetchCount, equals(callsAfterFirst));
  });

  test('Daily auto-sync does NOT mark today done if offline/all fetches fail', () async {
    final fakeNow = DateTime(2026, 12, 4, 8, 0);
    final offlineClient = MockClient((_) async => http.Response('Offline', 503));

    await db.investmentsDao.createAsset(
      AssetsCompanion.insert(
        id: 'asset-ptt-1',
        symbol: 'PTT',
        name: 'PTT PCL',
        assetType: 'thai_stock',
        currencyCode: 'THB',
        defaultAccountId: accountId,
        createdAt: fakeNow,
        updatedAt: fakeNow,
      ),
    );
    await db.investmentsDao.recordBuyTrade(
      assetId: 'asset-ptt-1',
      accountId: accountId,
      tradeDate: DateTime(2026, 11, 1),
      quantity: Decimal.parse('100'),
      priceOriginalSatang: 3500,
      pricePerUnitOriginal: Decimal.parse('35'),
      currencyCode: 'THB',
      fxRate: Decimal.one,
      feeThbSatang: 0,
    );

    final service = MarketPriceService(
      httpClient: offlineClient,
      isWebOverride: false,
      clock: () => fakeNow,
    );
    final controller = MarketPriceSyncController(
      investmentsDao: db.investmentsDao,
      service: service,
      clock: () => fakeNow,
      yahooRequestDelay: Duration.zero,
    );

    final prefs = await SharedPreferences.getInstance();
    final ran = await controller.syncOncePerDayIfNeeded(prefs: prefs);
    expect(ran, isFalse);
    expect(prefs.getString(MarketPriceSyncController.prefLastDailyAutoSyncDate), isNull);
  });
}
