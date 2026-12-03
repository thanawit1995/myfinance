import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/database/daos/investments_dao.dart';
import '../../../../core/database/database_provider.dart';
import '../domain/market_price_config.dart';
import '../domain/market_price_models.dart';
import 'market_price_service.dart';

/// Coordinates fetching live FX rates and market asset prices and persisting today's valuation snapshot.
class MarketPriceSyncController {
  final InvestmentsDao investmentsDao;
  final MarketPriceService service;
  final DateTime Function() _clock;
  final Duration yahooRequestDelay;

  MarketPriceSyncController({
    required this.investmentsDao,
    required this.service,
    DateTime Function()? clock,
    this.yahooRequestDelay = const Duration(milliseconds: 150),
  }) : _clock = clock ?? DateTime.now;

  /// Syncs USD/THB exchange rate and all supported active assets.
  ///
  /// When [persistToDb] is `true`, saves daily snapshots to `fx_rates` and `asset_prices`
  /// without ever touching historical trade lots or FIFO cost basis.
  Future<PortfolioPriceSyncReport> syncAllAssets({
    bool persistToDb = true,
    DateTime? valuationDate,
    bool forceRefresh = false,
  }) async {
    final now = _clock();
    final supersedeFuture = valuationDate == null;
    final refDate = valuationDate ?? now;
    final targetDate = DateTime(refDate.year, refDate.month, refDate.day);

    final activeAssets = await investmentsDao.getAssets();

    FxQuote? fxQuote;
    String? fxError;
    Decimal effectiveUsdThbRate;

    try {
      fxQuote = await service.fetchUsdThbRate(forceRefresh: forceRefresh);
      effectiveUsdThbRate = fxQuote.rate;
      if (persistToDb) {
        await investmentsDao.recordFxRate(
          baseCurrency: 'USD',
          targetCurrency: 'THB',
          rate: fxQuote.rate,
          effectiveDate: targetDate,
          note: 'Auto-synced via ${fxQuote.sourceName}',
          supersedeFutureDates: supersedeFuture,
        );
      }
    } catch (e) {
      fxError = e.toString();
      effectiveUsdThbRate = await investmentsDao.getLatestUsdFxRate();
    }

    final results = <PriceSyncItemResult>[];
    bool hasFetchedRateLimitedProvider = false;

    for (final asset in activeAssets) {
      final resolved = resolveAssetPriceSource(asset);

      if (resolved.provider == ResolvedPriceProvider.unsupportedGpf) {
        results.add(
          PriceSyncItemResult(
            asset: asset,
            status: PriceSyncItemStatus.skipped,
            reasonCode: PriceSyncReasonCode.gpfManual,
            currencyCode: asset.currencyCode,
          ),
        );
        continue;
      }

      if (resolved.provider == ResolvedPriceProvider.unsupportedBond) {
        results.add(
          PriceSyncItemResult(
            asset: asset,
            status: PriceSyncItemStatus.skipped,
            reasonCode: PriceSyncReasonCode.bondManual,
            currencyCode: asset.currencyCode,
          ),
        );
        continue;
      }

      if (resolved.provider == ResolvedPriceProvider.manual) {
        results.add(
          PriceSyncItemResult(
            asset: asset,
            status: PriceSyncItemStatus.skipped,
            reasonCode: PriceSyncReasonCode.manualMode,
            currencyCode: asset.currencyCode,
          ),
        );
        continue;
      }

      final latestRow = await investmentsDao.getLatestPriceForAsset(asset.id);
      Decimal? previousPrice;
      if (latestRow != null) {
        previousPrice = (latestRow.marketPriceOriginal != null
                ? Decimal.tryParse(latestRow.marketPriceOriginal!)
                : null) ??
            (Decimal.fromInt(latestRow.marketPriceOriginalSatang) * Decimal.parse('0.01'));
      }

      final isRateLimitedProvider = resolved.provider == ResolvedPriceProvider.yahoo ||
          resolved.provider == ResolvedPriceProvider.thaiMutualFund;
      if (isRateLimitedProvider &&
          hasFetchedRateLimitedProvider &&
          yahooRequestDelay > Duration.zero) {
        await Future<void>.delayed(yahooRequestDelay);
      }

      try {
        final quote = await service.fetchPriceForResolvedSource(
          resolved,
          forceRefresh: forceRefresh,
        );
        if (isRateLimitedProvider) {
          hasFetchedRateLimitedProvider = true;
        }

        final Decimal finalPriceOriginal;
        final Decimal assetFxRate;

        if (asset.currencyCode == 'THB' && quote.currencyCode == 'USD') {
          finalPriceOriginal = quote.price * effectiveUsdThbRate;
          assetFxRate = Decimal.one;
        } else if (asset.currencyCode == 'USD' && quote.currencyCode == 'THB') {
          finalPriceOriginal = (quote.price / effectiveUsdThbRate).toDecimal(scaleOnInfinitePrecision: 8);
          assetFxRate = effectiveUsdThbRate;
        } else {
          finalPriceOriginal = quote.price;
          assetFxRate = asset.currencyCode == 'USD' ? effectiveUsdThbRate : Decimal.one;
        }

        if (persistToDb) {
          final satang = (finalPriceOriginal * Decimal.fromInt(100)).round().toBigInt().toInt();
          await investmentsDao.recordAssetPrice(
            assetId: asset.id,
            priceDate: targetDate,
            marketPriceOriginalSatang: satang,
            marketPriceOriginal: finalPriceOriginal,
            fxRate: assetFxRate,
            supersedeFutureDates: supersedeFuture,
          );
        }

        results.add(
          PriceSyncItemResult(
            asset: asset,
            status: PriceSyncItemStatus.updated,
            reasonCode: PriceSyncReasonCode.none,
            previousPriceOriginal: previousPrice,
            newPriceOriginal: finalPriceOriginal,
            currencyCode: asset.currencyCode,
            sourceName: quote.sourceName,
          ),
        );
      } on WebProxyUnavailableException catch (e) {
        results.add(
          PriceSyncItemResult(
            asset: asset,
            status: PriceSyncItemStatus.failed,
            reasonCode: PriceSyncReasonCode.webProxyNeeded,
            errorDetail: e.message,
            previousPriceOriginal: previousPrice,
            currencyCode: asset.currencyCode,
          ),
        );
      } on WebProxyUpdateRequiredException catch (e) {
        results.add(
          PriceSyncItemResult(
            asset: asset,
            status: PriceSyncItemStatus.failed,
            reasonCode: PriceSyncReasonCode.webProxyUpdateNeeded,
            errorDetail: e.message,
            previousPriceOriginal: previousPrice,
            currencyCode: asset.currencyCode,
          ),
        );
      } on FundNotFoundException catch (e) {
        results.add(
          PriceSyncItemResult(
            asset: asset,
            status: PriceSyncItemStatus.failed,
            reasonCode: PriceSyncReasonCode.fundNotFound,
            errorDetail: e.fundCode,
            previousPriceOriginal: previousPrice,
            currencyCode: asset.currencyCode,
          ),
        );
      } catch (e) {
        results.add(
          PriceSyncItemResult(
            asset: asset,
            status: PriceSyncItemStatus.failed,
            reasonCode: PriceSyncReasonCode.fetchError,
            errorDetail: e.toString(),
            previousPriceOriginal: previousPrice,
            currencyCode: asset.currencyCode,
          ),
        );
      }
    }

    return PortfolioPriceSyncReport(
      syncedAt: now,
      fxQuote: fxQuote,
      fxError: fxError,
      results: results,
    );
  }

  /// Persists the FX rate and all updated asset prices from a previously fetched [report]
  /// without re-querying external APIs or modifying historical FIFO lots.
  Future<int> applySyncReport(
    PortfolioPriceSyncReport report, {
    DateTime? valuationDate,
  }) async {
    final now = _clock();
    final supersedeFuture = valuationDate == null;
    final refDate = valuationDate ?? now;
    final targetDate = DateTime(refDate.year, refDate.month, refDate.day);

    if (report.fxQuote != null) {
      await investmentsDao.recordFxRate(
        baseCurrency: 'USD',
        targetCurrency: 'THB',
        rate: report.fxQuote!.rate,
        effectiveDate: targetDate,
        note: 'Auto-synced via ${report.fxQuote!.sourceName}',
        supersedeFutureDates: supersedeFuture,
      );
    }

    final effectiveUsdThbRate =
        report.fxQuote?.rate ?? await investmentsDao.getLatestUsdFxRate();

    int savedCount = 0;
    for (final item in report.results) {
      if (item.status != PriceSyncItemStatus.updated || item.newPriceOriginal == null) {
        continue;
      }

      final finalPrice = item.newPriceOriginal!;
      final satang = (finalPrice * Decimal.fromInt(100)).round().toBigInt().toInt();
      final assetFxRate = item.currencyCode == 'USD' ? effectiveUsdThbRate : Decimal.one;

      await investmentsDao.recordAssetPrice(
        assetId: item.asset.id,
        priceDate: targetDate,
        marketPriceOriginalSatang: satang,
        marketPriceOriginal: finalPrice,
        fxRate: assetFxRate,
        supersedeFutureDates: supersedeFuture,
      );
      savedCount++;
    }

    return savedCount;
  }
}

final marketPriceServiceProvider = Provider<MarketPriceService>((ref) {
  return MarketPriceService();
});

final marketPriceSyncControllerProvider = Provider<MarketPriceSyncController>((ref) {
  return MarketPriceSyncController(
    investmentsDao: ref.watch(investmentsDaoProvider),
    service: ref.watch(marketPriceServiceProvider),
  );
});
