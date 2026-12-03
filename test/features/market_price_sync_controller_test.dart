import 'dart:convert';
import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';
import 'package:myfinance/features/investments/data/market_price_service.dart';
import 'package:myfinance/features/investments/data/market_price_sync_controller.dart';
import 'package:myfinance/features/investments/domain/market_price_models.dart';

void main() {
  late AppDatabase db;
  late String accountId;

  setUp(() async {
    db = AppDatabase.forTesting(inMemoryConnection());
    final accs = await db.accountsDao.getActiveAccounts();
    accountId = accs.first.id;
  });

  tearDown(() async {
    await db.close();
  });

  MockClient buildMockMarketClient({
    String fxRate = '34.123456',
    double nvdaPrice = 155.50,
    double pttPrice = 38.25,
    double goldPrice = 3650.75,
  }) {
    return MockClient((request) async {
      if (request.url.host == 'api.frankfurter.app') {
        return http.Response(
          jsonEncode({
            'amount': 1.0,
            'base': 'USD',
            'date': '2026-12-03',
            'rates': {'THB': fxRate},
          }),
          200,
        );
      }
      if (request.url.host == 'query1.finance.yahoo.com') {
        if (request.url.path.endsWith('/NVDA')) {
          return http.Response(
            jsonEncode({
              'chart': {
                'result': [
                  {
                    'meta': {'symbol': 'NVDA', 'currency': 'USD', 'regularMarketPrice': nvdaPrice},
                  },
                ],
              },
            }),
            200,
          );
        }
        if (request.url.path.endsWith('/PTT.BK')) {
          return http.Response(
            jsonEncode({
              'chart': {
                'result': [
                  {
                    'meta': {'symbol': 'PTT.BK', 'currency': 'THB', 'regularMarketPrice': pttPrice},
                  },
                ],
              },
            }),
            200,
          );
        }
      }
      if (request.url.host == 'api.gold-api.com') {
        return http.Response(
          jsonEncode({
            'symbol': 'XAU',
            'currency': 'USD',
            'price': goldPrice,
          }),
          200,
        );
      }
      if (request.url.host == 'www.finnomena.com') {
        if (request.url.path == '/fn3/api/fund/public/list') {
          return http.Response(
            jsonEncode([
              {'id': 'F000000RIA', 'short_code': 'K-SET50'},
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
      }
      return http.Response('Unhandled ${request.url}', 404);
    });
  }

  Future<void> seedSamplePortfolio() async {
    final now = DateTime(2026, 12, 3);
    await db.investmentsDao.createAsset(
      AssetsCompanion.insert(
        id: 'asset-nvda',
        symbol: 'NVDA',
        name: 'NVIDIA Corp',
        assetType: 'foreign_stock',
        currencyCode: 'USD',
        defaultAccountId: accountId,
        createdAt: now,
        updatedAt: now,
      ),
    );
    // Historical buy lot with locked historical FX 36.50
    await db.investmentsDao.recordBuyTrade(
      assetId: 'asset-nvda',
      accountId: accountId,
      tradeDate: DateTime(2025, 1, 30),
      quantity: Decimal.parse('2'),
      priceOriginalSatang: 12000,
      pricePerUnitOriginal: Decimal.parse('120.00'),
      currencyCode: 'USD',
      fxRate: Decimal.parse('36.50'),
      feeThbSatang: 0,
    );

    await db.investmentsDao.createAsset(
      AssetsCompanion.insert(
        id: 'asset-ptt',
        symbol: 'PTT',
        name: 'PTT PCL',
        assetType: 'thai_stock',
        currencyCode: 'THB',
        defaultAccountId: accountId,
        createdAt: now,
        updatedAt: now,
      ),
    );
    await db.investmentsDao.createAsset(
      AssetsCompanion.insert(
        id: 'asset-gold',
        symbol: 'MST-GOLD 99.99%',
        name: 'MST Gold 99.99%',
        assetType: 'gold',
        currencyCode: 'USD',
        defaultAccountId: accountId,
        createdAt: now,
        updatedAt: now,
      ),
    );
    await db.investmentsDao.createAsset(
      AssetsCompanion.insert(
        id: 'asset-fund',
        symbol: 'K-SET50',
        name: 'K-SET50 Fund',
        assetType: 'mutual_fund',
        currencyCode: 'THB',
        defaultAccountId: accountId,
        createdAt: now,
        updatedAt: now,
      ),
    );
    await db.investmentsDao.createAsset(
      AssetsCompanion.insert(
        id: 'asset-gpf',
        symbol: 'GPF',
        name: 'กบข.',
        assetType: 'mutual_fund',
        currencyCode: 'THB',
        defaultAccountId: accountId,
        createdAt: now,
        updatedAt: now,
      ),
    );
    await db.investmentsDao.createAsset(
      AssetsCompanion.insert(
        id: 'asset-unknown-fund',
        symbol: 'UNKNOWN-FUND',
        name: 'Unknown Fund',
        assetType: 'mutual_fund',
        currencyCode: 'THB',
        defaultAccountId: accountId,
        createdAt: now,
        updatedAt: now,
      ),
    );
    await db.investmentsDao.createAsset(
      AssetsCompanion.insert(
        id: 'asset-bond',
        symbol: 'GOV-2030',
        name: 'Thai Gov Bond',
        assetType: 'bond',
        currencyCode: 'THB',
        defaultAccountId: accountId,
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  test('syncAllAssets persists FX & prices without touching historical FIFO lots or duplicating daily rows', () async {
    await seedSamplePortfolio();

    final service = MarketPriceService(
      httpClient: buildMockMarketClient(),
      isWebOverride: false,
    );
    final controller = MarketPriceSyncController(
      investmentsDao: db.investmentsDao,
      service: service,
      clock: () => DateTime(2026, 12, 3, 14, 30),
      yahooRequestDelay: Duration.zero,
    );

    final report1 = await controller.syncAllAssets(persistToDb: true, forceRefresh: true);
    expect(report1.fxQuote, isNotNull);
    expect(report1.fxQuote!.rate, Decimal.parse('34.123456'));
    expect(report1.updatedCount, 4);
    expect(report1.skippedCount, 2);
    expect(report1.failedCount, 1);

    // Verify mutual fund updated, GPF & bond skipped, unknown fund failed with fundNotFound
    final fundResult = report1.results.firstWhere((r) => r.asset.id == 'asset-fund');
    final gpfResult = report1.results.firstWhere((r) => r.asset.id == 'asset-gpf');
    final unknownResult = report1.results.firstWhere((r) => r.asset.id == 'asset-unknown-fund');
    final bondResult = report1.results.firstWhere((r) => r.asset.id == 'asset-bond');
    expect(fundResult.status, PriceSyncItemStatus.updated);
    expect(fundResult.newPriceOriginal, Decimal.parse('39.3952'));
    expect(gpfResult.reasonCode, PriceSyncReasonCode.gpfManual);
    expect(unknownResult.reasonCode, PriceSyncReasonCode.fundNotFound);
    expect(bondResult.reasonCode, PriceSyncReasonCode.bondManual);

    final latestFund = await db.investmentsDao.getLatestPriceForAsset('asset-fund');
    expect(latestFund, isNotNull);
    expect(Decimal.parse(latestFund!.marketPriceOriginal!), Decimal.parse('39.3952'));
    expect(latestFund.marketPriceOriginalSatang, 3940);

    // Verify latest price & FX persisted accurately
    final latestNvda = await db.investmentsDao.getLatestPriceForAsset('asset-nvda');
    expect(latestNvda, isNotNull);
    expect(Decimal.parse(latestNvda!.marketPriceOriginal!), Decimal.parse('155.5'));
    expect(latestNvda.marketPriceOriginalSatang, 15550);
    expect(await db.investmentsDao.getLatestUsdFxRate(), Decimal.parse('34.123456'));

    // Verify historical buy lot is 100% untouched
    final lots = await (db.select(db.investmentLots)..where((l) => l.assetId.equals('asset-nvda'))).get();
    expect(lots.length, 1);
    expect(lots.first.fxRate, '36.5');
    expect(lots.first.costPerUnitOriginalSatang, 12000);
    expect(lots.first.totalCostThbSatang, 876000); // 2 * 120 * 36.50 * 100

    // Run a second sync on the SAME calendar day with updated prices -> no duplicate rows!
    final service2 = MarketPriceService(
      httpClient: buildMockMarketClient(fxRate: '34.250000', nvdaPrice: 158.00),
      isWebOverride: false,
    );
    final controller2 = MarketPriceSyncController(
      investmentsDao: db.investmentsDao,
      service: service2,
      clock: () => DateTime(2026, 12, 3, 18, 45),
      yahooRequestDelay: Duration.zero,
    );
    final report2 = await controller2.syncAllAssets(persistToDb: true, forceRefresh: true);
    expect(report2.updatedCount, 4);

    final nvdaItem2 = report2.results.firstWhere((r) => r.asset.id == 'asset-nvda');
    expect(nvdaItem2.previousPriceOriginal, Decimal.parse('155.5'));
    expect(nvdaItem2.newPriceOriginal, Decimal.parse('158'));

    final nvdaPrices = await (db.select(db.assetPrices)
          ..where((p) => p.assetId.equals('asset-nvda') & p.deletedAt.isNull()))
        .get();
    expect(nvdaPrices.length, 1);

    final dec3FxRows = await (db.select(db.fxRates)
          ..where((f) =>
              f.effectiveDate.equals(DateTime(2026, 12, 3)) &
              f.deletedAt.isNull()))
        .get();
    expect(dec3FxRows.length, 1);
    expect(dec3FxRows.first.rate, '34.250000');
  });

  test('syncAllAssets with persistToDb=false returns quotes without writing to DB', () async {
    await seedSamplePortfolio();

    final service = MarketPriceService(
      httpClient: buildMockMarketClient(),
      isWebOverride: false,
    );
    final controller = MarketPriceSyncController(
      investmentsDao: db.investmentsDao,
      service: service,
      yahooRequestDelay: Duration.zero,
    );

    final report = await controller.syncAllAssets(persistToDb: false, forceRefresh: true);
    expect(report.updatedCount, 4);
    expect(await db.investmentsDao.getLatestPriceForAsset('asset-nvda'), isNull);
  });

  test('live sync supersedes stale future end-of-month (Dec 31) prices & FX while keeping past month (Nov 30)', () async {
    await seedSamplePortfolio();

    // 1. Seed past month (2026-11-30) valuation
    await db.investmentsDao.recordAssetPrice(
      assetId: 'asset-nvda',
      priceDate: DateTime(2026, 11, 30),
      marketPriceOriginalSatang: 13500,
      marketPriceOriginal: Decimal.parse('135.00'),
      fxRate: Decimal.parse('34.500000'),
    );

    // 2. Seed stale future end-of-month (2026-12-31) valuation (as MonthlyValuationScreen previously wrote)
    await db.investmentsDao.recordAssetPrice(
      assetId: 'asset-nvda',
      priceDate: DateTime(2026, 12, 31),
      marketPriceOriginalSatang: 14000,
      marketPriceOriginal: Decimal.parse('140.00'),
      fxRate: Decimal.parse('35.000000'),
    );

    // 3. Run live sync on 2026-12-03
    final service = MarketPriceService(
      httpClient: buildMockMarketClient(fxRate: '34.123456', nvdaPrice: 155.50),
      isWebOverride: false,
    );
    final controller = MarketPriceSyncController(
      investmentsDao: db.investmentsDao,
      service: service,
      clock: () => DateTime(2026, 12, 3, 18, 50),
      yahooRequestDelay: Duration.zero,
    );

    final report = await controller.syncAllAssets(persistToDb: true, forceRefresh: true);
    expect(report.updatedCount, 4);

    // Latest price & portfolio summary must reflect 2026-12-03 live sync (155.5), NOT 2026-12-31 (140.0)
    final latestNvda = await db.investmentsDao.getLatestPriceForAsset('asset-nvda');
    expect(latestNvda, isNotNull);
    expect(Decimal.parse(latestNvda!.marketPriceOriginal!), Decimal.parse('155.5'));
    expect(await db.investmentsDao.getLatestUsdFxRate(), Decimal.parse('34.123456'));

    final summary = await db.investmentsDao.getPortfolioSummary();
    final nvdaHolding = summary.holdings.firstWhere((h) => h.asset.id == 'asset-nvda');
    expect(nvdaHolding.currentPriceOriginal, Decimal.parse('155.5'));
    expect(nvdaHolding.currentFxRate, Decimal.parse('34.123456'));

    // Historical 2026-11-30 price row must remain intact
    final activeNvdaPrices = await (db.select(db.assetPrices)
          ..where((p) => p.assetId.equals('asset-nvda') & p.deletedAt.isNull())
          ..orderBy([(p) => OrderingTerm.asc(p.priceDate)]))
        .get();
    expect(activeNvdaPrices.length, 2);
    expect(activeNvdaPrices.first.priceDate, DateTime(2026, 11, 30));
    expect(activeNvdaPrices.last.priceDate, DateTime(2026, 12, 3));
  });

  test('same-day price recorded earlier with later time-of-day is updated cleanly and kept by deduplicateAssetPrices', () async {
    await seedSamplePortfolio();

    // Simulate an earlier import on 2026-12-03 with a timestamp of 23:59 inserted directly
    final oldNow = DateTime(2026, 12, 3, 10, 0);
    await db.into(db.assetPrices).insert(
          AssetPricesCompanion.insert(
            id: 'old-same-day-later-hour',
            assetId: 'asset-nvda',
            priceDate: DateTime(2026, 12, 3, 23, 59),
            marketPriceOriginalSatang: 14500,
            fxRate: '34.900000',
            marketPriceThbSatang: 506050,
            marketPriceOriginal: const Value('145.00'),
            createdAt: oldNow,
            updatedAt: oldNow,
          ),
        );

    final service = MarketPriceService(
      httpClient: buildMockMarketClient(nvdaPrice: 162.25),
      isWebOverride: false,
    );
    final controller = MarketPriceSyncController(
      investmentsDao: db.investmentsDao,
      service: service,
      clock: () => DateTime(2026, 12, 3, 18, 55),
      yahooRequestDelay: Duration.zero,
    );
    await controller.syncAllAssets(persistToDb: true, forceRefresh: true);
    await db.investmentsDao.deduplicateAssetPrices();

    final latestNvda = await db.investmentsDao.getLatestPriceForAsset('asset-nvda');
    expect(latestNvda, isNotNull);
    expect(Decimal.parse(latestNvda!.marketPriceOriginal!), Decimal.parse('162.25'));
  });

  test('preview sync (persistToDb=false) followed by applySyncReport saves exact FX and asset prices', () async {
    await seedSamplePortfolio();

    // Seed stale future end-of-month (Dec 31) and historical (Nov 30) prices
    await db.investmentsDao.recordAssetPrice(
      assetId: 'asset-nvda',
      priceDate: DateTime(2026, 11, 30),
      marketPriceOriginalSatang: 13500,
      marketPriceOriginal: Decimal.parse('135.00'),
      fxRate: Decimal.parse('34.500000'),
    );
    await db.investmentsDao.recordAssetPrice(
      assetId: 'asset-nvda',
      priceDate: DateTime(2026, 12, 31),
      marketPriceOriginalSatang: 14000,
      marketPriceOriginal: Decimal.parse('140.00'),
      fxRate: Decimal.parse('35.000000'),
    );

    final service = MarketPriceService(
      httpClient: buildMockMarketClient(fxRate: '34.080000', nvdaPrice: 164.50),
      isWebOverride: false,
    );
    final controller = MarketPriceSyncController(
      investmentsDao: db.investmentsDao,
      service: service,
      clock: () => DateTime(2026, 12, 3, 19, 20),
      yahooRequestDelay: Duration.zero,
    );

    // 1. Preview only — DB must NOT be modified yet
    final report = await controller.syncAllAssets(persistToDb: false, forceRefresh: true);
    expect(report.updatedCount, 4);
    expect(
      Decimal.parse((await db.investmentsDao.getLatestPriceForAsset('asset-nvda'))!.marketPriceOriginal!),
      Decimal.parse('140'),
    );
    expect(await db.investmentsDao.getLatestUsdFxRate(), Decimal.parse('35.000000'));

    // 2. User taps Save -> applySyncReport persists everything and supersedes Dec 31
    final savedCount = await controller.applySyncReport(report);
    expect(savedCount, 4);

    final updatedNvda = await db.investmentsDao.getLatestPriceForAsset('asset-nvda');
    expect(updatedNvda, isNotNull);
    expect(Decimal.parse(updatedNvda!.marketPriceOriginal!), Decimal.parse('164.5'));
    expect(await db.investmentsDao.getLatestUsdFxRate(), Decimal.parse('34.080000'));

    final updatedFund = await db.investmentsDao.getLatestPriceForAsset('asset-fund');
    expect(updatedFund, isNotNull);
    expect(Decimal.parse(updatedFund!.marketPriceOriginal!), Decimal.parse('39.3952'));

    // Historical Nov 30 price and historical buy lot remain intact
    final nvdaRows = await (db.select(db.assetPrices)
          ..where((p) => p.assetId.equals('asset-nvda') & p.deletedAt.isNull()))
        .get();
    expect(nvdaRows.length, 2);

    final lots = await (db.select(db.investmentLots)..where((l) => l.assetId.equals('asset-nvda'))).get();
    expect(lots.first.fxRate, '36.5');
  });
}
