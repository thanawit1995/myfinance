import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/database/daos/investments_dao.dart';
import '../../../../core/database/database_provider.dart';
import '../domain/market_price_config.dart';
import '../domain/market_price_models.dart';
import 'market_price_service.dart';

/// Coordinates fetching live FX rates and market asset prices and persisting daily valuation snapshots.
class MarketPriceSyncController {
  static const String prefLastDailyAutoSyncDate = 'last_daily_auto_market_price_sync_date';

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

  static String formatLocalDateKey(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  Decimal _convertQuotePriceToAssetCurrency(
    Decimal quotePrice,
    String quoteCurrency,
    String assetCurrency,
    Decimal effectiveUsdThbRate,
  ) {
    if (assetCurrency == 'THB' && quoteCurrency == 'USD') {
      return quotePrice * effectiveUsdThbRate;
    }
    if (assetCurrency == 'USD' && quoteCurrency == 'THB') {
      return (quotePrice / effectiveUsdThbRate).toDecimal(scaleOnInfinitePrecision: 8);
    }
    return quotePrice;
  }

  Future<void> _persistAssetWithPreviousReference({
    required String assetId,
    required String assetCurrencyCode,
    required DateTime targetDate,
    required Decimal currentPriceOriginal,
    required Decimal? previousCloseOriginal,
    required Decimal effectiveUsdThbRate,
    required bool supersedeFutureDates,
  }) async {
    final assetFxRate = assetCurrencyCode == 'USD' ? effectiveUsdThbRate : Decimal.one;
    final satang = (currentPriceOriginal * Decimal.fromInt(100)).round().toBigInt().toInt();

    await investmentsDao.recordAssetPrice(
      assetId: assetId,
      priceDate: targetDate,
      marketPriceOriginalSatang: satang,
      marketPriceOriginal: currentPriceOriginal,
      fxRate: assetFxRate,
      supersedeFutureDates: supersedeFutureDates,
      syncFxRate: false,
    );

    if (previousCloseOriginal != null && previousCloseOriginal > Decimal.zero) {
      final prevDay = targetDate.subtract(const Duration(days: 1));
      final alreadyExists = await investmentsDao.hasPriceForAssetOnDay(assetId, prevDay);
      if (!alreadyExists) {
        final prevSatang = (previousCloseOriginal * Decimal.fromInt(100)).round().toBigInt().toInt();
        await investmentsDao.recordAssetPrice(
          assetId: assetId,
          priceDate: prevDay,
          marketPriceOriginalSatang: prevSatang,
          marketPriceOriginal: previousCloseOriginal,
          fxRate: assetFxRate,
          supersedeFutureDates: false,
          syncFxRate: false,
        );
      }
    }
  }

  /// Auto-syncs portfolio market prices once per calendar day across all devices (Option A).
  ///
  /// Returns `true` if fresh prices were fetched and persisted during this run.
  Future<bool> syncOncePerDayIfNeeded({SharedPreferences? prefs}) async {
    final now = _clock();
    final todayKey = formatLocalDateKey(now);
    final todayStart = DateTime(now.year, now.month, now.day);

    final sp = prefs ?? await SharedPreferences.getInstance();
    if (sp.getString(prefLastDailyAutoSyncDate) == todayKey) {
      return false;
    }

    final activeAssets = await investmentsDao.getAssets();
    if (activeAssets.isEmpty) {
      return false;
    }

    // Option A (shared across devices): if another device already synced today's prices via cloud sync,
    // reuse those synced prices instead of fetching redundantly.
    if (await investmentsDao.hasAnyAssetPriceOnDay(todayStart)) {
      await sp.setString(prefLastDailyAutoSyncDate, todayKey);
      return false;
    }

    final report = await syncAllAssets(persistToDb: true, forceRefresh: false);
    if (report.updatedCount > 0 || report.fxQuote != null) {
      await sp.setString(prefLastDailyAutoSyncDate, todayKey);
      return true;
    }
    return false;
  }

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

    final latestPricesByAsset = await investmentsDao.getLatestPricesForAllAssets();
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

      final latestRow = latestPricesByAsset[asset.id];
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

        final finalPriceOriginal = _convertQuotePriceToAssetCurrency(
          quote.price,
          quote.currencyCode,
          asset.currencyCode,
          effectiveUsdThbRate,
        );
        final marketPrevCloseOriginal = quote.previousClosePrice != null
            ? _convertQuotePriceToAssetCurrency(
                quote.previousClosePrice!,
                quote.currencyCode,
                asset.currencyCode,
                effectiveUsdThbRate,
              )
            : null;

        if (persistToDb) {
          await _persistAssetWithPreviousReference(
            assetId: asset.id,
            assetCurrencyCode: asset.currencyCode,
            targetDate: targetDate,
            currentPriceOriginal: finalPriceOriginal,
            previousCloseOriginal: marketPrevCloseOriginal,
            effectiveUsdThbRate: effectiveUsdThbRate,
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
            marketPreviousCloseOriginal: marketPrevCloseOriginal,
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

      await _persistAssetWithPreviousReference(
        assetId: item.asset.id,
        assetCurrencyCode: item.currencyCode,
        targetDate: targetDate,
        currentPriceOriginal: item.newPriceOriginal!,
        previousCloseOriginal: item.marketPreviousCloseOriginal,
        effectiveUsdThbRate: effectiveUsdThbRate,
        supersedeFutureDates: supersedeFuture,
      );
      savedCount++;
    }

    return savedCount;
  }
}

final marketPriceServiceProvider = Provider<MarketPriceService>((ref) {
  final service = MarketPriceService();
  ref.onDispose(service.dispose);
  return service;
});

final marketPriceSyncControllerProvider = Provider<MarketPriceSyncController>((ref) {
  return MarketPriceSyncController(
    investmentsDao: ref.watch(investmentsDaoProvider),
    service: ref.watch(marketPriceServiceProvider),
  );
});
