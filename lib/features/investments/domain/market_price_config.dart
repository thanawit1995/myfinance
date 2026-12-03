import 'dart:convert';
import '../../../../core/database/app_database.dart';

/// User-selectable or automatic price sync mode stored inside [Asset.extraDetailsJson].
enum PriceSyncMode {
  auto('auto'),
  yahoo('yahoo'),
  thaiMutualFund('thai_mutual_fund'),
  goldSpotUsd('gold_spot_usd'),
  goldTh965('gold_th_965'),
  binance('binance'),
  manual('manual');

  final String key;
  const PriceSyncMode(this.key);

  static PriceSyncMode fromKey(String? raw) {
    for (final mode in PriceSyncMode.values) {
      if (mode.key == raw) return mode;
    }
    return PriceSyncMode.auto;
  }
}

/// Persisted price-sync configuration inside [Asset.extraDetailsJson].
class AssetPriceSyncConfig {
  final PriceSyncMode mode;
  final String? customSymbol;

  const AssetPriceSyncConfig({
    this.mode = PriceSyncMode.auto,
    this.customSymbol,
  });

  static const String _modeJsonKey = 'priceSyncMode';
  static const String _symbolJsonKey = 'priceSyncSymbol';

  /// Safely decodes [extraDetailsJson] without throwing on malformed or empty strings.
  static AssetPriceSyncConfig fromExtraDetailsJson(String? extraDetailsJson) {
    if (extraDetailsJson == null || extraDetailsJson.trim().isEmpty) {
      return const AssetPriceSyncConfig();
    }
    try {
      final decoded = jsonDecode(extraDetailsJson);
      if (decoded is! Map<String, dynamic>) {
        return const AssetPriceSyncConfig();
      }
      final mode = PriceSyncMode.fromKey(decoded[_modeJsonKey]?.toString());
      final rawSymbol = decoded[_symbolJsonKey]?.toString().trim();
      final customSymbol = (rawSymbol == null || rawSymbol.isEmpty) ? null : rawSymbol.toUpperCase();
      return AssetPriceSyncConfig(mode: mode, customSymbol: customSymbol);
    } catch (_) {
      return const AssetPriceSyncConfig();
    }
  }

  /// Merges [config] into [existingJson] while preserving unrelated keys (such as bond fields).
  static String? mergeIntoExtraDetailsJson(String? existingJson, AssetPriceSyncConfig config) {
    final Map<String, dynamic> map = {};
    if (existingJson != null && existingJson.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(existingJson);
        if (decoded is Map<String, dynamic>) {
          map.addAll(decoded);
        }
      } catch (_) {}
    }

    if (config.mode == PriceSyncMode.auto) {
      map.remove(_modeJsonKey);
    } else {
      map[_modeJsonKey] = config.mode.key;
    }

    final trimmedSymbol = config.customSymbol?.trim().toUpperCase();
    if (trimmedSymbol == null || trimmedSymbol.isEmpty) {
      map.remove(_symbolJsonKey);
    } else {
      map[_symbolJsonKey] = trimmedSymbol;
    }

    if (map.isEmpty) return null;
    return jsonEncode(map);
  }
}

/// Concrete provider resolved for an asset during market price syncing.
enum ResolvedPriceProvider {
  yahoo,
  thaiMutualFund,
  goldSpotUsd,
  goldTh965,
  binance,
  unsupportedGpf,
  unsupportedBond,
  manual,
}

/// Normalizes a Thai mutual fund short code by trimming and collapsing whitespace.
String normalizeFundCode(String raw) {
  return raw.trim().replaceAll(RegExp(r'\s+'), ' ').toUpperCase();
}

/// Returns `true` if [asset] represents a Thailand Government Pension Fund (กบข. / GPF) holding.
bool isGpfAsset(Asset asset) {
  final sym = normalizeFundCode(asset.symbol);
  final nameNorm = normalizeFundCode(asset.name);
  if (sym == 'GPF' || sym.startsWith('GPF ') || sym.startsWith('GPF-')) {
    return true;
  }
  if (sym.contains('กบข') || nameNorm.contains('กบข')) {
    return true;
  }
  if (nameNorm == 'GPF' || nameNorm.contains('GOVERNMENT PENSION FUND')) {
    return true;
  }
  return false;
}

/// Fully resolved provider, query ticker, and expected quote currency for an [Asset].
class ResolvedPriceSource {
  final ResolvedPriceProvider provider;
  final String querySymbol;
  final String expectedCurrency;

  const ResolvedPriceSource({
    required this.provider,
    required this.querySymbol,
    required this.expectedCurrency,
  });
}

String _defaultYahooSymbol(Asset asset) {
  final clean = asset.symbol.trim().toUpperCase();
  if (asset.assetType == 'thai_stock') {
    return clean.endsWith('.BK') ? clean : '$clean.BK';
  }
  return clean;
}

String _normalizeBinanceSymbol(String rawSymbol) {
  var clean = rawSymbol.trim().toUpperCase().replaceAll(RegExp(r'[\s/_]+'), '');
  if (clean.endsWith('-USD')) {
    clean = '${clean.substring(0, clean.length - 4)}USDT';
  } else if (clean.endsWith('-USDT')) {
    clean = '${clean.substring(0, clean.length - 5)}USDT';
  } else if (clean.endsWith('USD') && !clean.endsWith('USDT')) {
    clean = '${clean.substring(0, clean.length - 3)}USDT';
  } else if (!clean.endsWith('USDT') && !clean.endsWith('BUSD') && !clean.endsWith('USDC')) {
    clean = '${clean}USDT';
  }
  return clean;
}

/// Resolves which free market data provider and ticker should be queried for [asset].
ResolvedPriceSource resolveAssetPriceSource(Asset asset) {
  final config = AssetPriceSyncConfig.fromExtraDetailsJson(asset.extraDetailsJson);
  final symbolUpper = asset.symbol.trim().toUpperCase();
  final customUpper = config.customSymbol?.trim().toUpperCase();
  final effectiveCustom = (customUpper != null && customUpper.isNotEmpty) ? customUpper : null;

  switch (config.mode) {
    case PriceSyncMode.manual:
      return ResolvedPriceSource(
        provider: ResolvedPriceProvider.manual,
        querySymbol: symbolUpper,
        expectedCurrency: asset.currencyCode,
      );
    case PriceSyncMode.yahoo:
      return ResolvedPriceSource(
        provider: ResolvedPriceProvider.yahoo,
        querySymbol: effectiveCustom ?? _defaultYahooSymbol(asset),
        expectedCurrency: asset.assetType == 'thai_stock' ? 'THB' : asset.currencyCode,
      );
    case PriceSyncMode.thaiMutualFund:
      return ResolvedPriceSource(
        provider: ResolvedPriceProvider.thaiMutualFund,
        querySymbol: effectiveCustom ?? normalizeFundCode(asset.symbol),
        expectedCurrency: 'THB',
      );
    case PriceSyncMode.goldSpotUsd:
      return const ResolvedPriceSource(
        provider: ResolvedPriceProvider.goldSpotUsd,
        querySymbol: 'XAU',
        expectedCurrency: 'USD',
      );
    case PriceSyncMode.goldTh965:
      return const ResolvedPriceSource(
        provider: ResolvedPriceProvider.goldTh965,
        querySymbol: 'TH_GOLD_965',
        expectedCurrency: 'THB',
      );
    case PriceSyncMode.binance:
      return ResolvedPriceSource(
        provider: ResolvedPriceProvider.binance,
        querySymbol: _normalizeBinanceSymbol(effectiveCustom ?? symbolUpper),
        expectedCurrency: 'USD',
      );
    case PriceSyncMode.auto:
      break;
  }

  switch (asset.assetType) {
    case 'mutual_fund':
      if (effectiveCustom == null && isGpfAsset(asset)) {
        return ResolvedPriceSource(
          provider: ResolvedPriceProvider.unsupportedGpf,
          querySymbol: symbolUpper,
          expectedCurrency: asset.currencyCode,
        );
      }
      return ResolvedPriceSource(
        provider: ResolvedPriceProvider.thaiMutualFund,
        querySymbol: effectiveCustom ?? normalizeFundCode(asset.symbol),
        expectedCurrency: 'THB',
      );
    case 'bond':
      return ResolvedPriceSource(
        provider: ResolvedPriceProvider.unsupportedBond,
        querySymbol: symbolUpper,
        expectedCurrency: asset.currencyCode,
      );
    case 'thai_stock':
      return ResolvedPriceSource(
        provider: ResolvedPriceProvider.yahoo,
        querySymbol: effectiveCustom ?? _defaultYahooSymbol(asset),
        expectedCurrency: 'THB',
      );
    case 'foreign_stock':
    case 'etf':
      return ResolvedPriceSource(
        provider: ResolvedPriceProvider.yahoo,
        querySymbol: effectiveCustom ?? symbolUpper,
        expectedCurrency: asset.currencyCode,
      );
    case 'gold':
      final isUsdSpotGold = asset.currencyCode == 'USD' ||
          symbolUpper.contains('99.99') ||
          symbolUpper.contains('XAU') ||
          symbolUpper.contains('SPOT') ||
          symbolUpper.contains('MST-GOLD');
      if (isUsdSpotGold) {
        return const ResolvedPriceSource(
          provider: ResolvedPriceProvider.goldSpotUsd,
          querySymbol: 'XAU',
          expectedCurrency: 'USD',
        );
      }
      return const ResolvedPriceSource(
        provider: ResolvedPriceProvider.goldTh965,
        querySymbol: 'TH_GOLD_965',
        expectedCurrency: 'THB',
      );
    case 'crypto':
      return ResolvedPriceSource(
        provider: ResolvedPriceProvider.binance,
        querySymbol: _normalizeBinanceSymbol(effectiveCustom ?? symbolUpper),
        expectedCurrency: 'USD',
      );
    default:
      return ResolvedPriceSource(
        provider: ResolvedPriceProvider.manual,
        querySymbol: symbolUpper,
        expectedCurrency: asset.currencyCode,
      );
  }
}
