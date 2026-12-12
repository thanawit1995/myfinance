import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../domain/market_price_config.dart';

class AssetSearchSuggestion {
  final String symbol;
  final String displayName;
  final String assetType; // thai_stock, foreign_stock, etf, mutual_fund, crypto, gold
  final String market;
  final String currencyCode; // THB, USD
  final PriceSyncMode priceSyncMode;
  final String? priceSyncSymbol;
  final String? logoUrl;

  const AssetSearchSuggestion({
    required this.symbol,
    required this.displayName,
    required this.assetType,
    required this.market,
    required this.currencyCode,
    required this.priceSyncMode,
    this.priceSyncSymbol,
    this.logoUrl,
  });

  /// Stores a lightweight icon reference (`logo:SYM|URL` or `ticker:SYM`)
  /// instead of large base64 PNG blobs.
  String get iconKey {
    final cleanSym = symbol.trim().toUpperCase();
    final url = logoUrl?.trim();
    if (url != null && url.isNotEmpty && (url.startsWith('http://') || url.startsWith('https://'))) {
      return 'logo:$cleanSym|$url';
    }
    return 'ticker:$cleanSym';
  }
}

class AssetSearchService {
  static const Duration _requestTimeout = Duration(seconds: 5);

  /// Built-in popular Thai/US stocks, ETFs, Crypto & Gold presets (works offline & instantaneously).
  static const List<AssetSearchSuggestion> popularPresets = [
    AssetSearchSuggestion(
      symbol: 'BDMS',
      displayName: 'Bangkok Dusit Medical Services',
      assetType: 'thai_stock',
      market: 'SET',
      currencyCode: 'THB',
      priceSyncMode: PriceSyncMode.yahoo,
      priceSyncSymbol: 'BDMS.BK',
    ),
    AssetSearchSuggestion(
      symbol: 'PTT',
      displayName: 'PTT Public Company Limited',
      assetType: 'thai_stock',
      market: 'SET',
      currencyCode: 'THB',
      priceSyncMode: PriceSyncMode.yahoo,
      priceSyncSymbol: 'PTT.BK',
    ),
    AssetSearchSuggestion(
      symbol: 'ADVANC',
      displayName: 'Advanced Info Service',
      assetType: 'thai_stock',
      market: 'SET',
      currencyCode: 'THB',
      priceSyncMode: PriceSyncMode.yahoo,
      priceSyncSymbol: 'ADVANC.BK',
    ),
    AssetSearchSuggestion(
      symbol: 'AOT',
      displayName: 'Airports of Thailand',
      assetType: 'thai_stock',
      market: 'SET',
      currencyCode: 'THB',
      priceSyncMode: PriceSyncMode.yahoo,
      priceSyncSymbol: 'AOT.BK',
    ),
    AssetSearchSuggestion(
      symbol: 'CPALL',
      displayName: 'CP ALL Public Company Limited',
      assetType: 'thai_stock',
      market: 'SET',
      currencyCode: 'THB',
      priceSyncMode: PriceSyncMode.yahoo,
      priceSyncSymbol: 'CPALL.BK',
    ),
    AssetSearchSuggestion(
      symbol: 'VOO',
      displayName: 'Vanguard S&P 500 ETF',
      assetType: 'etf',
      market: 'NYSE',
      currencyCode: 'USD',
      priceSyncMode: PriceSyncMode.yahoo,
      priceSyncSymbol: 'VOO',
    ),
    AssetSearchSuggestion(
      symbol: 'QQQ',
      displayName: 'Invesco QQQ Trust',
      assetType: 'etf',
      market: 'NASDAQ',
      currencyCode: 'USD',
      priceSyncMode: PriceSyncMode.yahoo,
      priceSyncSymbol: 'QQQ',
    ),
    AssetSearchSuggestion(
      symbol: 'JEPQ',
      displayName: 'JPMorgan Nasdaq Equity Premium Income ETF',
      assetType: 'etf',
      market: 'NASDAQ',
      currencyCode: 'USD',
      priceSyncMode: PriceSyncMode.yahoo,
      priceSyncSymbol: 'JEPQ',
    ),
    AssetSearchSuggestion(
      symbol: 'NVDA',
      displayName: 'NVIDIA Corporation',
      assetType: 'foreign_stock',
      market: 'NASDAQ',
      currencyCode: 'USD',
      priceSyncMode: PriceSyncMode.yahoo,
      priceSyncSymbol: 'NVDA',
    ),
    AssetSearchSuggestion(
      symbol: 'AAPL',
      displayName: 'Apple Inc.',
      assetType: 'foreign_stock',
      market: 'NASDAQ',
      currencyCode: 'USD',
      priceSyncMode: PriceSyncMode.yahoo,
      priceSyncSymbol: 'AAPL',
    ),
    AssetSearchSuggestion(
      symbol: 'O',
      displayName: 'Realty Income Corporation',
      assetType: 'foreign_stock',
      market: 'NYSE',
      currencyCode: 'USD',
      priceSyncMode: PriceSyncMode.yahoo,
      priceSyncSymbol: 'O',
    ),
    AssetSearchSuggestion(
      symbol: 'BTC',
      displayName: 'Bitcoin',
      assetType: 'crypto',
      market: 'Binance',
      currencyCode: 'USD',
      priceSyncMode: PriceSyncMode.binance,
      priceSyncSymbol: 'BTCUSDT',
      logoUrl: 'https://assets.coingecko.com/coins/images/1/small/bitcoin.png',
    ),
    AssetSearchSuggestion(
      symbol: 'ETH',
      displayName: 'Ethereum',
      assetType: 'crypto',
      market: 'Binance',
      currencyCode: 'USD',
      priceSyncMode: PriceSyncMode.binance,
      priceSyncSymbol: 'ETHUSDT',
      logoUrl: 'https://assets.coingecko.com/coins/images/279/small/ethereum.png',
    ),
    AssetSearchSuggestion(
      symbol: 'GOLD96.5',
      displayName: 'ทองคำแท่ง 96.5%',
      assetType: 'gold',
      market: 'สมาคมค้าทองคำ',
      currencyCode: 'THB',
      priceSyncMode: PriceSyncMode.goldTh965,
    ),
    AssetSearchSuggestion(
      symbol: 'GOLD99.99',
      displayName: 'ทองคำแท่ง 99.99% (Spot)',
      assetType: 'gold',
      market: 'Gold Spot',
      currencyCode: 'USD',
      priceSyncMode: PriceSyncMode.goldSpotUsd,
    ),
  ];

  static List<AssetSearchSuggestion> searchPresets(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return popularPresets;
    return popularPresets.where((item) {
      return item.symbol.toLowerCase().contains(q) ||
          item.displayName.toLowerCase().contains(q) ||
          item.market.toLowerCase().contains(q);
    }).toList();
  }

  /// Parses Yahoo Finance `/v1/finance/search` JSON payload.
  static List<AssetSearchSuggestion> parseYahooSearchJson(Map<String, dynamic> json) {
    final quotes = json['quotes'];
    if (quotes is! List) return const [];

    final results = <AssetSearchSuggestion>[];
    for (final raw in quotes) {
      if (raw is! Map<String, dynamic>) continue;
      final rawSymbol = (raw['symbol'] ?? '').toString().trim();
      if (rawSymbol.isEmpty) continue;

      final quoteType = (raw['quoteType'] ?? '').toString().toUpperCase();
      if (quoteType != 'EQUITY' &&
          quoteType != 'ETF' &&
          quoteType != 'MUTUALFUND' &&
          quoteType != 'CRYPTOCURRENCY') {
        continue;
      }

      final exchange = (raw['exchange'] ?? raw['exchDisp'] ?? '').toString().toUpperCase();
      final isThaiSet = rawSymbol.toUpperCase().endsWith('.BK') ||
          exchange == 'SET' ||
          exchange == 'BKK';

      String assetType;
      String currencyCode;
      PriceSyncMode syncMode;
      String market;
      String displaySymbol = rawSymbol.toUpperCase();

      if (quoteType == 'CRYPTOCURRENCY') {
        assetType = 'crypto';
        currencyCode = 'USD';
        syncMode = PriceSyncMode.binance;
        market = 'Crypto';
        if (displaySymbol.contains('-')) {
          displaySymbol = displaySymbol.split('-').first;
        }
      } else if (isThaiSet) {
        assetType = quoteType == 'MUTUALFUND' ? 'mutual_fund' : 'thai_stock';
        currencyCode = 'THB';
        syncMode = quoteType == 'MUTUALFUND' ? PriceSyncMode.thaiMutualFund : PriceSyncMode.yahoo;
        market = 'SET';
        if (displaySymbol.endsWith('.BK')) {
          displaySymbol = displaySymbol.substring(0, displaySymbol.length - 3);
        }
      } else if (quoteType == 'ETF') {
        assetType = 'etf';
        currencyCode = 'USD';
        syncMode = PriceSyncMode.yahoo;
        market = exchange.isNotEmpty ? exchange : 'US ETF';
      } else if (quoteType == 'MUTUALFUND') {
        assetType = 'mutual_fund';
        currencyCode = 'USD';
        syncMode = PriceSyncMode.yahoo;
        market = exchange.isNotEmpty ? exchange : 'Fund';
      } else {
        assetType = 'foreign_stock';
        currencyCode = 'USD';
        syncMode = PriceSyncMode.yahoo;
        market = exchange.isNotEmpty ? exchange : 'US';
      }

      final displayName = (raw['longname'] ?? raw['shortname'] ?? displaySymbol)
          .toString()
          .trim();

      results.add(AssetSearchSuggestion(
        symbol: displaySymbol,
        displayName: displayName.isEmpty ? displaySymbol : displayName,
        assetType: assetType,
        market: market,
        currencyCode: currencyCode,
        priceSyncMode: syncMode,
        priceSyncSymbol: quoteType == 'CRYPTOCURRENCY'
            ? '${displaySymbol}USDT'
            : rawSymbol.toUpperCase(),
      ));
    }
    return results;
  }

  /// Parses CoinGecko `/api/v3/search` JSON payload.
  static List<AssetSearchSuggestion> parseCoinGeckoSearchJson(Map<String, dynamic> json) {
    final coins = json['coins'];
    if (coins is! List) return const [];

    final results = <AssetSearchSuggestion>[];
    for (final raw in coins.take(5)) {
      if (raw is! Map<String, dynamic>) continue;
      final symbol = (raw['symbol'] ?? '').toString().trim().toUpperCase();
      final name = (raw['name'] ?? '').toString().trim();
      if (symbol.isEmpty || name.isEmpty) continue;

      final logo = (raw['large'] ?? raw['thumb'])?.toString().trim();
      results.add(AssetSearchSuggestion(
        symbol: symbol,
        displayName: name,
        assetType: 'crypto',
        market: 'Crypto',
        currencyCode: 'USD',
        priceSyncMode: PriceSyncMode.binance,
        priceSyncSymbol: '${symbol}USDT',
        logoUrl: (logo != null && logo.startsWith('http')) ? logo : null,
      ));
    }
    return results;
  }

  /// Searches local presets + Yahoo Finance + CoinGecko in parallel with graceful offline fallback.
  static Future<List<AssetSearchSuggestion>> search(
    String query, {
    http.Client? client,
  }) async {
    final q = query.trim();
    if (q.isEmpty) return popularPresets;

    final localMatches = searchPresets(q);
    if (q.length < 2) return localMatches;

    final httpClient = client ?? http.Client();
    final ownsClient = client == null;

    try {
      final yahooFuture = _searchYahoo(httpClient, q);
      final cgFuture = _searchCoinGecko(httpClient, q);

      final responses = await Future.wait([yahooFuture, cgFuture]);
      final merged = <String, AssetSearchSuggestion>{};

      // Local presets first for Thai stocks / gold / popular picks
      for (final item in localMatches) {
        merged['${item.symbol}|${item.assetType}'] = item;
      }
      // Prefer CoinGecko entries for crypto since they include official logos
      for (final item in responses[1]) {
        merged['${item.symbol}|${item.assetType}'] = item;
      }
      for (final item in responses[0]) {
        final key = '${item.symbol}|${item.assetType}';
        merged.putIfAbsent(key, () => item);
      }

      return merged.values.take(15).toList();
    } catch (e) {
      debugPrint('[AssetSearch] Search fallback to local presets: $e');
      return localMatches;
    } finally {
      if (ownsClient) {
        httpClient.close();
      }
    }
  }

  static Future<List<AssetSearchSuggestion>> _searchYahoo(
    http.Client client,
    String query,
  ) async {
    try {
      final uri = Uri.https('query1.finance.yahoo.com', '/v1/finance/search', {
        'q': query,
        'quotesCount': '8',
        'newsCount': '0',
      });
      final res = await client.get(uri, headers: {
        'Accept': 'application/json',
        'User-Agent': 'Mozilla/5.0',
      }).timeout(_requestTimeout);
      if (res.statusCode != 200) return const [];
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) {
        return parseYahooSearchJson(decoded);
      }
    } catch (e) {
      debugPrint('[AssetSearch] Yahoo search note: $e');
    }
    return const [];
  }

  static Future<List<AssetSearchSuggestion>> _searchCoinGecko(
    http.Client client,
    String query,
  ) async {
    try {
      final uri = Uri.https('api.coingecko.com', '/api/v3/search', {
        'query': query,
      });
      final res = await client.get(uri, headers: {
        'Accept': 'application/json',
      }).timeout(_requestTimeout);
      if (res.statusCode != 200) return const [];
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) {
        return parseCoinGeckoSearchJson(decoded);
      }
    } catch (e) {
      debugPrint('[AssetSearch] CoinGecko search note: $e');
    }
    return const [];
  }
}
