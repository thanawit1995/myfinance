import 'package:decimal/decimal.dart';
import '../../../../core/database/app_database.dart';

/// Quote for an exchange rate pair (e.g. USD/THB) returned by a free FX provider.
class FxQuote {
  final String baseCurrency;
  final String targetCurrency;
  final Decimal rate;
  final String sourceName;
  final DateTime asOfDate;

  const FxQuote({
    required this.baseCurrency,
    required this.targetCurrency,
    required this.rate,
    required this.sourceName,
    required this.asOfDate,
  });
}

/// Quote for a single market asset returned by a free price provider.
class AssetPriceQuote {
  final String symbol;
  final Decimal price;
  final Decimal? previousClosePrice;
  final String currencyCode;
  final String sourceName;
  final DateTime asOfDate;

  const AssetPriceQuote({
    required this.symbol,
    required this.price,
    this.previousClosePrice,
    required this.currencyCode,
    required this.sourceName,
    required this.asOfDate,
  });
}

/// Outcome status for an individual asset during a portfolio price sync run.
enum PriceSyncItemStatus {
  updated,
  skipped,
  failed,
}

/// Reason code explaining why an asset was skipped or failed during price sync.
enum PriceSyncReasonCode {
  none,
  gpfManual,
  fundNotFound,
  bondManual,
  manualMode,
  webProxyNeeded,
  webProxyUpdateNeeded,
  fetchError,
}

/// Per-asset result item displayed in the Market Price Sync Summary sheet.
class PriceSyncItemResult {
  final Asset asset;
  final PriceSyncItemStatus status;
  final PriceSyncReasonCode reasonCode;
  final String? errorDetail;
  final Decimal? previousPriceOriginal;
  final Decimal? newPriceOriginal;
  final Decimal? marketPreviousCloseOriginal;
  final String currencyCode;
  final String? sourceName;

  const PriceSyncItemResult({
    required this.asset,
    required this.status,
    this.reasonCode = PriceSyncReasonCode.none,
    this.errorDetail,
    this.previousPriceOriginal,
    this.newPriceOriginal,
    this.marketPreviousCloseOriginal,
    required this.currencyCode,
    this.sourceName,
  });
}

/// Full report of a portfolio market price and FX rate sync run.
class PortfolioPriceSyncReport {
  final DateTime syncedAt;
  final FxQuote? fxQuote;
  final String? fxError;
  final List<PriceSyncItemResult> results;

  const PortfolioPriceSyncReport({
    required this.syncedAt,
    this.fxQuote,
    this.fxError,
    required this.results,
  });

  int get updatedCount => results.where((r) => r.status == PriceSyncItemStatus.updated).length;
  int get skippedCount => results.where((r) => r.status == PriceSyncItemStatus.skipped).length;
  int get failedCount => results.where((r) => r.status == PriceSyncItemStatus.failed).length;
}
