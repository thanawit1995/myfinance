import 'dart:convert';
import 'package:decimal/decimal.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import '../../../../core/sync/supabase_config.dart';
import '../domain/market_price_config.dart';
import '../domain/market_price_models.dart';

/// Thrown on Web builds when the Supabase Edge Function `market-price-proxy` is not deployed or unreachable.
class WebProxyUnavailableException implements Exception {
  final String message;
  const WebProxyUnavailableException([
    this.message = 'Supabase Edge Function market-price-proxy is not available',
  ]);

  @override
  String toString() => 'WebProxyUnavailableException: $message';
}

/// Thrown on Web builds when `market-price-proxy` is an older Phase A version that does not yet support mutual funds.
class WebProxyUpdateRequiredException implements Exception {
  final String message;
  const WebProxyUpdateRequiredException([
    this.message = 'Supabase Edge Function market-price-proxy needs to be updated for Thai mutual funds',
  ]);

  @override
  String toString() => 'WebProxyUpdateRequiredException: $message';
}

/// Thrown when a Thai mutual fund short code cannot be matched in the public fund directory.
class FundNotFoundException implements Exception {
  final String fundCode;
  const FundNotFoundException(this.fundCode);

  @override
  String toString() => 'FundNotFoundException: $fundCode';
}

class _CachedEntry<T> {
  final T value;
  final DateTime fetchedAt;

  const _CachedEntry(this.value, this.fetchedAt);
}

/// Free (0 THB, keyless) market data client for FX rates, US/Thai stocks, ETFs, gold, and crypto.
class MarketPriceService {
  static const String _browserUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36';
  static const Duration _requestTimeout = Duration(seconds: 10);

  final http.Client _httpClient;
  final bool _isWeb;
  final String _supabaseProjectUrl;
  final String _supabaseAnonKey;
  final Duration cacheTtl;
  final Duration fundDirectoryCacheTtl;
  final DateTime Function() _clock;

  final Map<String, _CachedEntry<FxQuote>> _fxCache = {};
  final Map<String, _CachedEntry<AssetPriceQuote>> _quoteCache = {};
  Map<String, String>? _finnomenaFundIdByNormalizedCode;
  Map<String, String>? _finnomenaFundIdByCompactCode;
  DateTime? _finnomenaDirectoryFetchedAt;

  MarketPriceService({
    http.Client? httpClient,
    bool? isWebOverride,
    String? supabaseProjectUrl,
    String? supabaseAnonKey,
    this.cacheTtl = const Duration(minutes: 5),
    this.fundDirectoryCacheTtl = const Duration(hours: 1),
    DateTime Function()? clock,
  })  : _httpClient = httpClient ?? http.Client(),
        _isWeb = isWebOverride ?? kIsWeb,
        _supabaseProjectUrl = supabaseProjectUrl ?? SupabaseConfig.projectUrl,
        _supabaseAnonKey = supabaseAnonKey ?? SupabaseConfig.anonKey,
        _clock = clock ?? DateTime.now;

  void clearCache() {
    _fxCache.clear();
    _quoteCache.clear();
    _finnomenaFundIdByNormalizedCode = null;
    _finnomenaFundIdByCompactCode = null;
    _finnomenaDirectoryFetchedAt = null;
  }

  bool _isFresh(DateTime fetchedAt) {
    return _clock().difference(fetchedAt) < cacheTtl;
  }

  Decimal _parsePositiveDecimal(dynamic rawValue, String label) {
    if (rawValue == null) {
      throw FormatException('Missing numeric value for $label');
    }
    final cleaned = rawValue.toString().replaceAll(',', '').trim();
    final parsed = Decimal.tryParse(cleaned);
    if (parsed == null || parsed <= Decimal.zero) {
      throw FormatException('Invalid positive decimal for $label: $rawValue');
    }
    return parsed;
  }

  /// Fetches the latest USD/THB exchange rate using Frankfurter (primary) with ExchangeRate-API fallback.
  Future<FxQuote> fetchUsdThbRate({bool forceRefresh = false}) async {
    const cacheKey = 'USD_THB';
    if (!forceRefresh) {
      final cached = _fxCache[cacheKey];
      if (cached != null && _isFresh(cached.fetchedAt)) {
        return cached.value;
      }
    }

    Object? primaryError;

    // 1. Primary: Frankfurter API (ECB reference rate)
    try {
      final response = await _httpClient
          .get(Uri.parse('https://api.frankfurter.app/latest?from=USD&to=THB'))
          .timeout(_requestTimeout);
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final rates = decoded['rates'] as Map<String, dynamic>?;
        final rate = _parsePositiveDecimal(rates?['THB'], 'Frankfurter USD/THB');
        final asOfDate = DateTime.tryParse(decoded['date']?.toString() ?? '') ?? _clock();
        final quote = FxQuote(
          baseCurrency: 'USD',
          targetCurrency: 'THB',
          rate: rate,
          sourceName: 'Frankfurter (ECB)',
          asOfDate: asOfDate,
        );
        _fxCache[cacheKey] = _CachedEntry(quote, _clock());
        return quote;
      }
      primaryError = 'HTTP ${response.statusCode}';
    } catch (e) {
      primaryError = e;
    }

    // 2. Fallback: ExchangeRate-API Open Access
    try {
      final response = await _httpClient
          .get(Uri.parse('https://open.er-api.com/v6/latest/USD'))
          .timeout(_requestTimeout);
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        if (decoded['result'] == 'success') {
          final rates = decoded['rates'] as Map<String, dynamic>?;
          final rate = _parsePositiveDecimal(rates?['THB'], 'ExchangeRate-API USD/THB');
          final quote = FxQuote(
            baseCurrency: 'USD',
            targetCurrency: 'THB',
            rate: rate,
            sourceName: 'ExchangeRate-API',
            asOfDate: _clock(),
          );
          _fxCache[cacheKey] = _CachedEntry(quote, _clock());
          return quote;
        }
      }
      throw Exception('ExchangeRate-API returned HTTP ${response.statusCode}');
    } catch (fallbackError) {
      throw Exception('FX rate fetch failed (primary: $primaryError, fallback: $fallbackError)');
    }
  }

  /// Fetches a stock/ETF/commodity price from Yahoo Finance v8 Chart API (or via Edge Function on Web).
  Future<AssetPriceQuote> fetchYahooPrice(
    String yahooSymbol, {
    bool forceRefresh = false,
  }) async {
    final cleanSymbol = yahooSymbol.trim().toUpperCase();
    final cacheKey = 'YAHOO:$cleanSymbol';
    if (!forceRefresh) {
      final cached = _quoteCache[cacheKey];
      if (cached != null && _isFresh(cached.fetchedAt)) {
        return cached.value;
      }
    }

    final AssetPriceQuote quote;
    if (_isWeb) {
      quote = await _fetchYahooViaWebProxy(cleanSymbol);
    } else {
      quote = await _fetchYahooDirect(cleanSymbol);
    }

    _quoteCache[cacheKey] = _CachedEntry(quote, _clock());
    return quote;
  }

  Future<AssetPriceQuote> _fetchYahooDirect(String cleanSymbol) async {
    final url = Uri.parse(
      'https://query1.finance.yahoo.com/v8/finance/chart/${Uri.encodeComponent(cleanSymbol)}?range=1d&interval=1d',
    );
    final response = await _httpClient
        .get(url, headers: const {'User-Agent': _browserUserAgent})
        .timeout(_requestTimeout);

    if (response.statusCode != 200) {
      throw Exception('Yahoo Finance HTTP ${response.statusCode} for $cleanSymbol');
    }

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final chart = decoded['chart'] as Map<String, dynamic>?;
    final results = chart?['result'] as List<dynamic>?;
    if (results == null || results.isEmpty) {
      throw FormatException('Empty Yahoo chart result for $cleanSymbol');
    }

    final meta = (results.first as Map<String, dynamic>)['meta'] as Map<String, dynamic>?;
    if (meta == null) {
      throw FormatException('Missing Yahoo meta for $cleanSymbol');
    }

    final rawPrice = meta['regularMarketPrice'] ?? meta['chartPreviousClose'];
    final price = _parsePositiveDecimal(rawPrice, 'Yahoo $cleanSymbol');
    final currency = (meta['currency']?.toString().trim().isNotEmpty ?? false)
        ? meta['currency'].toString().trim().toUpperCase()
        : (cleanSymbol.endsWith('.BK') ? 'THB' : 'USD');

    final marketTimeSec = meta['regularMarketTime'];
    final asOfDate = marketTimeSec is int
        ? DateTime.fromMillisecondsSinceEpoch(marketTimeSec * 1000, isUtc: true).toLocal()
        : _clock();

    return AssetPriceQuote(
      symbol: cleanSymbol,
      price: price,
      currencyCode: currency,
      sourceName: 'Yahoo Finance',
      asOfDate: asOfDate,
    );
  }

  Future<AssetPriceQuote> _fetchYahooViaWebProxy(String cleanSymbol) async {
    final url = Uri.parse('$_supabaseProjectUrl/functions/v1/market-price-proxy');
    late final http.Response response;
    try {
      response = await _httpClient
          .post(
            url,
            headers: {
              'Content-Type': 'application/json',
              'apikey': _supabaseAnonKey,
              'Authorization': 'Bearer $_supabaseAnonKey',
            },
            body: jsonEncode({
              'symbols': [cleanSymbol],
            }),
          )
          .timeout(_requestTimeout);
    } catch (e) {
      throw WebProxyUnavailableException('Unable to reach market-price-proxy: $e');
    }

    if (response.statusCode == 404) {
      throw const WebProxyUnavailableException('market-price-proxy returned 404');
    }
    if (response.statusCode != 200) {
      throw Exception('market-price-proxy HTTP ${response.statusCode}');
    }

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final quotes = decoded['quotes'] as Map<String, dynamic>?;
    final entry = quotes?[cleanSymbol] as Map<String, dynamic>?;
    if (entry == null) {
      final errors = decoded['errors'] as Map<String, dynamic>?;
      final errDetail = errors?[cleanSymbol]?.toString() ?? 'No quote returned';
      throw Exception('Proxy quote missing for $cleanSymbol: $errDetail');
    }

    final price = _parsePositiveDecimal(entry['price'], 'Proxy Yahoo $cleanSymbol');
    final currency = (entry['currency']?.toString().trim().isNotEmpty ?? false)
        ? entry['currency'].toString().trim().toUpperCase()
        : (cleanSymbol.endsWith('.BK') ? 'THB' : 'USD');
    final marketTimeSec = entry['marketTime'];
    final asOfDate = marketTimeSec is int
        ? DateTime.fromMillisecondsSinceEpoch(marketTimeSec * 1000, isUtc: true).toLocal()
        : _clock();

    return AssetPriceQuote(
      symbol: cleanSymbol,
      price: price,
      currencyCode: currency,
      sourceName: 'Yahoo Finance (Proxy)',
      asOfDate: asOfDate,
    );
  }

  /// Fetches global spot gold price in USD/oz via Gold-API with Yahoo GC=F fallback.
  Future<AssetPriceQuote> fetchGoldSpotUsd({bool forceRefresh = false}) async {
    const cacheKey = 'GOLD_SPOT_USD';
    if (!forceRefresh) {
      final cached = _quoteCache[cacheKey];
      if (cached != null && _isFresh(cached.fetchedAt)) {
        return cached.value;
      }
    }

    Object? primaryError;
    try {
      final response = await _httpClient
          .get(Uri.parse('https://api.gold-api.com/price/XAU'))
          .timeout(_requestTimeout);
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final price = _parsePositiveDecimal(decoded['price'], 'Gold-API XAU');
        final quote = AssetPriceQuote(
          symbol: 'XAU',
          price: price,
          currencyCode: 'USD',
          sourceName: 'Gold-API (XAU/USD)',
          asOfDate: DateTime.tryParse(decoded['updatedAt']?.toString() ?? '')?.toLocal() ?? _clock(),
        );
        _quoteCache[cacheKey] = _CachedEntry(quote, _clock());
        return quote;
      }
      primaryError = 'HTTP ${response.statusCode}';
    } catch (e) {
      primaryError = e;
    }

    try {
      final fallback = await fetchYahooPrice('GC=F', forceRefresh: forceRefresh);
      final quote = AssetPriceQuote(
        symbol: 'GC=F',
        price: fallback.price,
        currencyCode: 'USD',
        sourceName: 'Yahoo Finance (Gold Futures)',
        asOfDate: fallback.asOfDate,
      );
      _quoteCache[cacheKey] = _CachedEntry(quote, _clock());
      return quote;
    } catch (fallbackError) {
      throw Exception('Gold spot fetch failed (primary: $primaryError, fallback: $fallbackError)');
    }
  }

  /// Fetches Thai Gold 96.5% bar buyback price (THB per Baht weight) from Thai Gold Association feeds.
  Future<AssetPriceQuote> fetchThaiGold965({bool forceRefresh = false}) async {
    const cacheKey = 'TH_GOLD_965';
    if (!forceRefresh) {
      final cached = _quoteCache[cacheKey];
      if (cached != null && _isFresh(cached.fetchedAt)) {
        return cached.value;
      }
    }

    Object? primaryError;

    // 1. Primary: api.chnwt.dev
    try {
      final response = await _httpClient
          .get(Uri.parse('https://api.chnwt.dev/thai-gold-api/latest'))
          .timeout(_requestTimeout);
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final respObj = decoded['response'] as Map<String, dynamic>?;
        final priceObj = respObj?['price'] as Map<String, dynamic>?;
        final goldBar = priceObj?['gold_bar'] as Map<String, dynamic>?;
        final buyPrice = _parsePositiveDecimal(goldBar?['buy'], 'Thai Gold 96.5% Buy');
        final quote = AssetPriceQuote(
          symbol: 'TH_GOLD_965',
          price: buyPrice,
          currencyCode: 'THB',
          sourceName: 'สมาคมค้าทองคำ (รับซื้อ)',
          asOfDate: _clock(),
        );
        _quoteCache[cacheKey] = _CachedEntry(quote, _clock());
        return quote;
      }
      primaryError = 'HTTP ${response.statusCode}';
    } catch (e) {
      primaryError = e;
    }

    // 2. Fallback: ราคาทองไทย.com
    try {
      final response = await _httpClient
          .get(Uri.parse('https://xn--42cg1cb9cb6etbb7p.com/api/v1/latest'))
          .timeout(_requestTimeout);
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final assoc = decoded['association'] as Map<String, dynamic>?;
        final bar965 = assoc?['bar_965'] as Map<String, dynamic>?;
        final buyPrice = _parsePositiveDecimal(bar965?['buy'], 'Thai Gold 96.5% Fallback');
        final quote = AssetPriceQuote(
          symbol: 'TH_GOLD_965',
          price: buyPrice,
          currencyCode: 'THB',
          sourceName: 'ราคาทองไทย (สมาคมฯ รับซื้อ)',
          asOfDate: _clock(),
        );
        _quoteCache[cacheKey] = _CachedEntry(quote, _clock());
        return quote;
      }
      throw Exception('Thai gold fallback HTTP ${response.statusCode}');
    } catch (fallbackError) {
      throw Exception('Thai gold fetch failed (primary: $primaryError, fallback: $fallbackError)');
    }
  }

  /// Fetches spot crypto price from Binance Public Market Data API (no key, CORS-enabled).
  Future<AssetPriceQuote> fetchBinanceCrypto(
    String binanceSymbol, {
    bool forceRefresh = false,
  }) async {
    final cleanSymbol = binanceSymbol.trim().toUpperCase();
    final cacheKey = 'BINANCE:$cleanSymbol';
    if (!forceRefresh) {
      final cached = _quoteCache[cacheKey];
      if (cached != null && _isFresh(cached.fetchedAt)) {
        return cached.value;
      }
    }

    final url = Uri.parse(
      'https://data-api.binance.vision/api/v3/ticker/price?symbol=${Uri.encodeComponent(cleanSymbol)}',
    );
    final response = await _httpClient.get(url).timeout(_requestTimeout);
    if (response.statusCode != 200) {
      throw Exception('Binance HTTP ${response.statusCode} for $cleanSymbol');
    }

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final price = _parsePositiveDecimal(decoded['price'], 'Binance $cleanSymbol');
    final quote = AssetPriceQuote(
      symbol: cleanSymbol,
      price: price,
      currencyCode: 'USD',
      sourceName: 'Binance',
      asOfDate: _clock(),
    );
    _quoteCache[cacheKey] = _CachedEntry(quote, _clock());
    return quote;
  }

  String _compactFundCode(String raw) {
    return normalizeFundCode(raw).replaceAll(RegExp(r'[\s\-]+'), '');
  }

  Future<void> _ensureFinnomenaDirectoryLoaded() async {
    final fetchedAt = _finnomenaDirectoryFetchedAt;
    if (_finnomenaFundIdByNormalizedCode != null &&
        fetchedAt != null &&
        _clock().difference(fetchedAt) < fundDirectoryCacheTtl) {
      return;
    }

    final url = Uri.parse('https://www.finnomena.com/fn3/api/fund/public/list');
    final response = await _httpClient
        .get(url, headers: const {'User-Agent': _browserUserAgent})
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw Exception('Finnomena fund list HTTP ${response.statusCode}');
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! List) {
      throw const FormatException('Unexpected Finnomena fund list payload');
    }

    final byNormalized = <String, String>{};
    final byCompact = <String, String>{};
    for (final item in decoded) {
      if (item is Map<String, dynamic>) {
        final id = item['id']?.toString().trim();
        final shortCode = item['short_code']?.toString();
        if (id != null && id.isNotEmpty && shortCode != null && shortCode.trim().isNotEmpty) {
          final norm = normalizeFundCode(shortCode);
          byNormalized.putIfAbsent(norm, () => id);
          byCompact.putIfAbsent(_compactFundCode(shortCode), () => id);
        }
      }
    }

    _finnomenaFundIdByNormalizedCode = byNormalized;
    _finnomenaFundIdByCompactCode = byCompact;
    _finnomenaDirectoryFetchedAt = _clock();
  }

  /// Fetches the latest THB NAV for a Thai mutual fund via Finnomena (native) or Supabase Edge Function (Web).
  Future<AssetPriceQuote> fetchThaiMutualFundNav(
    String fundCode, {
    bool forceRefresh = false,
  }) async {
    final normalizedKey = normalizeFundCode(fundCode);
    final cacheKey = 'TH_FUND:$normalizedKey';
    if (!forceRefresh) {
      final cached = _quoteCache[cacheKey];
      if (cached != null && _isFresh(cached.fetchedAt)) {
        return cached.value;
      }
    }

    final AssetPriceQuote quote;
    if (_isWeb) {
      quote = await _fetchThaiMutualFundViaWebProxy(normalizedKey);
    } else {
      quote = await _fetchThaiMutualFundDirect(normalizedKey);
    }

    _quoteCache[cacheKey] = _CachedEntry(quote, _clock());
    return quote;
  }

  Future<AssetPriceQuote> _fetchThaiMutualFundDirect(String normalizedKey) async {
    await _ensureFinnomenaDirectoryLoaded();

    final fundId = _finnomenaFundIdByNormalizedCode?[normalizedKey] ??
        _finnomenaFundIdByCompactCode?[_compactFundCode(normalizedKey)];
    if (fundId == null || fundId.isEmpty) {
      throw FundNotFoundException(normalizedKey);
    }

    final url = Uri.parse(
      'https://www.finnomena.com/fn3/api/fund/v2/public/funds/${Uri.encodeComponent(fundId)}/latest',
    );
    final response = await _httpClient
        .get(url, headers: const {'User-Agent': _browserUserAgent})
        .timeout(_requestTimeout);
    if (response.statusCode != 200) {
      throw Exception('Finnomena NAV HTTP ${response.statusCode} for $normalizedKey');
    }

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    final data = decoded['data'] as Map<String, dynamic>?;
    if (data == null) {
      throw FormatException('Missing Finnomena NAV data for $normalizedKey');
    }

    final price = _parsePositiveDecimal(data['value'], 'Finnomena NAV $normalizedKey');
    final asOfDate = DateTime.tryParse(data['date']?.toString() ?? '')?.toLocal() ?? _clock();

    return AssetPriceQuote(
      symbol: normalizedKey,
      price: price,
      currencyCode: 'THB',
      sourceName: 'Finnomena (NAV)',
      asOfDate: asOfDate,
    );
  }

  Future<AssetPriceQuote> _fetchThaiMutualFundViaWebProxy(String normalizedKey) async {
    final url = Uri.parse('$_supabaseProjectUrl/functions/v1/market-price-proxy');
    late final http.Response response;
    try {
      response = await _httpClient
          .post(
            url,
            headers: {
              'Content-Type': 'application/json',
              'apikey': _supabaseAnonKey,
              'Authorization': 'Bearer $_supabaseAnonKey',
            },
            body: jsonEncode({
              'mutualFunds': [normalizedKey],
            }),
          )
          .timeout(const Duration(seconds: 20));
    } catch (e) {
      throw WebProxyUnavailableException('Unable to reach market-price-proxy: $e');
    }

    if (response.statusCode == 404) {
      throw const WebProxyUnavailableException('market-price-proxy returned 404');
    }
    if (response.statusCode == 400 && response.body.contains('No valid symbols provided')) {
      throw const WebProxyUpdateRequiredException();
    }
    if (response.statusCode != 200) {
      throw Exception('market-price-proxy HTTP ${response.statusCode}');
    }

    final decoded = jsonDecode(response.body) as Map<String, dynamic>;
    if (!decoded.containsKey('mutualFundQuotes')) {
      throw const WebProxyUpdateRequiredException();
    }

    final quotes = decoded['mutualFundQuotes'] as Map<String, dynamic>?;
    final entry = quotes?[normalizedKey] as Map<String, dynamic>?;
    if (entry == null) {
      final errors = decoded['mutualFundErrors'] as Map<String, dynamic>?;
      final errCode = errors?[normalizedKey]?.toString();
      if (errCode == 'NOT_FOUND') {
        throw FundNotFoundException(normalizedKey);
      }
      throw Exception('Proxy NAV missing for $normalizedKey: ${errCode ?? "Unknown error"}');
    }

    final price = _parsePositiveDecimal(entry['price'], 'Proxy NAV $normalizedKey');
    final currency = (entry['currency']?.toString().trim().isNotEmpty ?? false)
        ? entry['currency'].toString().trim().toUpperCase()
        : 'THB';
    final asOfDate = DateTime.tryParse(entry['navDate']?.toString() ?? '')?.toLocal() ?? _clock();
    final sourceName = entry['sourceName']?.toString().trim().isNotEmpty == true
        ? entry['sourceName'].toString().trim()
        : 'Finnomena (NAV)';

    return AssetPriceQuote(
      symbol: normalizedKey,
      price: price,
      currencyCode: currency,
      sourceName: sourceName,
      asOfDate: asOfDate,
    );
  }

  /// Dispatches to the appropriate free provider based on [ResolvedPriceSource].
  Future<AssetPriceQuote> fetchPriceForResolvedSource(
    ResolvedPriceSource source, {
    bool forceRefresh = false,
  }) {
    switch (source.provider) {
      case ResolvedPriceProvider.yahoo:
        return fetchYahooPrice(source.querySymbol, forceRefresh: forceRefresh);
      case ResolvedPriceProvider.thaiMutualFund:
        return fetchThaiMutualFundNav(source.querySymbol, forceRefresh: forceRefresh);
      case ResolvedPriceProvider.goldSpotUsd:
        return fetchGoldSpotUsd(forceRefresh: forceRefresh);
      case ResolvedPriceProvider.goldTh965:
        return fetchThaiGold965(forceRefresh: forceRefresh);
      case ResolvedPriceProvider.binance:
        return fetchBinanceCrypto(source.querySymbol, forceRefresh: forceRefresh);
      case ResolvedPriceProvider.unsupportedGpf:
      case ResolvedPriceProvider.unsupportedBond:
      case ResolvedPriceProvider.manual:
        throw UnsupportedError('Provider ${source.provider} is not auto-fetched');
    }
  }
}
