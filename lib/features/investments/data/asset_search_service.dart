import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../../../../core/catalog/bank_catalog.dart';
import '../domain/market_price_config.dart';

class AssetSearchSuggestion {
  final String symbol;
  final String displayName;
  final String assetType; // thai_stock, foreign_stock, etf, mutual_fund, crypto, gold, bond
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

  static const Map<String, String> _curatedDomainLogoUrls = {
    'BDMS.BK': 'https://www.google.com/s2/favicons?domain=bdms.co.th&sz=128',
    'ADVANC.BK': 'https://www.google.com/s2/favicons?domain=ais.th&sz=128',
  };

  static const Map<String, String> _bankTickerToCatalogId = {
    'KBANK.BK': 'kbank',
    'SCB.BK': 'scb',
    'BBL.BK': 'bbl',
    'KTB.BK': 'ktb',
    'BAY.BK': 'bay',
    'TTB.BK': 'ttb',
    'KKP.BK': 'kkp',
    'TISCO.BK': 'tisco',
  };

  /// Generates a crisp square/circular logo URL for Thai SET (`.BK`), US stocks, and ETFs,
  /// overriding symbols whose upstream Parqet badge is stretched or distorted.
  static String? buildStockLogoUrl(String? priceSyncSymbol, String assetType) {
    if (assetType != 'thai_stock' && assetType != 'foreign_stock' && assetType != 'etf') {
      return null;
    }
    final clean = priceSyncSymbol?.trim().toUpperCase();
    if (clean == null || clean.isEmpty) return null;

    final domainLogo = _curatedDomainLogoUrls[clean];
    if (domainLogo != null) return domainLogo;

    final bankId = _bankTickerToCatalogId[clean];
    if (bankId != null) {
      final bankLogo = BankCatalog.findById(bankId)?.logoUrl;
      if (bankLogo != null && bankLogo.isNotEmpty) {
        return bankLogo;
      }
    }

    return 'https://assets.parqet.com/logos/symbol/${Uri.encodeComponent(clean)}?format=png';
  }

  /// Built-in popular Thai/US stocks, ETFs, Crypto & Gold presets (works offline & instantaneously).
  static final List<AssetSearchSuggestion> popularPresets = [
    AssetSearchSuggestion(
      symbol: 'BDMS',
      displayName: 'Bangkok Dusit Medical Services',
      assetType: 'thai_stock',
      market: 'SET',
      currencyCode: 'THB',
      priceSyncMode: PriceSyncMode.yahoo,
      priceSyncSymbol: 'BDMS.BK',
      logoUrl: buildStockLogoUrl('BDMS.BK', 'thai_stock'),
    ),
    AssetSearchSuggestion(
      symbol: 'PTT',
      displayName: 'PTT Public Company Limited',
      assetType: 'thai_stock',
      market: 'SET',
      currencyCode: 'THB',
      priceSyncMode: PriceSyncMode.yahoo,
      priceSyncSymbol: 'PTT.BK',
      logoUrl: buildStockLogoUrl('PTT.BK', 'thai_stock'),
    ),
    AssetSearchSuggestion(
      symbol: 'ADVANC',
      displayName: 'Advanced Info Service',
      assetType: 'thai_stock',
      market: 'SET',
      currencyCode: 'THB',
      priceSyncMode: PriceSyncMode.yahoo,
      priceSyncSymbol: 'ADVANC.BK',
      logoUrl: buildStockLogoUrl('ADVANC.BK', 'thai_stock'),
    ),
    AssetSearchSuggestion(
      symbol: 'AOT',
      displayName: 'Airports of Thailand',
      assetType: 'thai_stock',
      market: 'SET',
      currencyCode: 'THB',
      priceSyncMode: PriceSyncMode.yahoo,
      priceSyncSymbol: 'AOT.BK',
      logoUrl: buildStockLogoUrl('AOT.BK', 'thai_stock'),
    ),
    AssetSearchSuggestion(
      symbol: 'CPALL',
      displayName: 'CP ALL Public Company Limited',
      assetType: 'thai_stock',
      market: 'SET',
      currencyCode: 'THB',
      priceSyncMode: PriceSyncMode.yahoo,
      priceSyncSymbol: 'CPALL.BK',
      logoUrl: buildStockLogoUrl('CPALL.BK', 'thai_stock'),
    ),
    AssetSearchSuggestion(
      symbol: 'KBANK',
      displayName: 'Kasikornbank Public Company Limited',
      assetType: 'thai_stock',
      market: 'SET',
      currencyCode: 'THB',
      priceSyncMode: PriceSyncMode.yahoo,
      priceSyncSymbol: 'KBANK.BK',
      logoUrl: buildStockLogoUrl('KBANK.BK', 'thai_stock'),
    ),
    AssetSearchSuggestion(
      symbol: 'SCB',
      displayName: 'SCB X Public Company Limited',
      assetType: 'thai_stock',
      market: 'SET',
      currencyCode: 'THB',
      priceSyncMode: PriceSyncMode.yahoo,
      priceSyncSymbol: 'SCB.BK',
      logoUrl: buildStockLogoUrl('SCB.BK', 'thai_stock'),
    ),
    AssetSearchSuggestion(
      symbol: 'VOO',
      displayName: 'Vanguard S&P 500 ETF',
      assetType: 'etf',
      market: 'NYSE',
      currencyCode: 'USD',
      priceSyncMode: PriceSyncMode.yahoo,
      priceSyncSymbol: 'VOO',
      logoUrl: buildStockLogoUrl('VOO', 'etf'),
    ),
    AssetSearchSuggestion(
      symbol: 'QQQ',
      displayName: 'Invesco QQQ Trust',
      assetType: 'etf',
      market: 'NASDAQ',
      currencyCode: 'USD',
      priceSyncMode: PriceSyncMode.yahoo,
      priceSyncSymbol: 'QQQ',
      logoUrl: buildStockLogoUrl('QQQ', 'etf'),
    ),
    AssetSearchSuggestion(
      symbol: 'JEPQ',
      displayName: 'JPMorgan Nasdaq Equity Premium Income ETF',
      assetType: 'etf',
      market: 'NASDAQ',
      currencyCode: 'USD',
      priceSyncMode: PriceSyncMode.yahoo,
      priceSyncSymbol: 'JEPQ',
      logoUrl: buildStockLogoUrl('JEPQ', 'etf'),
    ),
    AssetSearchSuggestion(
      symbol: 'SCHD',
      displayName: 'Schwab U.S. Dividend Equity ETF',
      assetType: 'etf',
      market: 'NYSE',
      currencyCode: 'USD',
      priceSyncMode: PriceSyncMode.yahoo,
      priceSyncSymbol: 'SCHD',
      logoUrl: buildStockLogoUrl('SCHD', 'etf'),
    ),
    AssetSearchSuggestion(
      symbol: 'NVDA',
      displayName: 'NVIDIA Corporation',
      assetType: 'foreign_stock',
      market: 'NASDAQ',
      currencyCode: 'USD',
      priceSyncMode: PriceSyncMode.yahoo,
      priceSyncSymbol: 'NVDA',
      logoUrl: buildStockLogoUrl('NVDA', 'foreign_stock'),
    ),
    AssetSearchSuggestion(
      symbol: 'AAPL',
      displayName: 'Apple Inc.',
      assetType: 'foreign_stock',
      market: 'NASDAQ',
      currencyCode: 'USD',
      priceSyncMode: PriceSyncMode.yahoo,
      priceSyncSymbol: 'AAPL',
      logoUrl: buildStockLogoUrl('AAPL', 'foreign_stock'),
    ),
    AssetSearchSuggestion(
      symbol: 'MSFT',
      displayName: 'Microsoft Corporation',
      assetType: 'foreign_stock',
      market: 'NASDAQ',
      currencyCode: 'USD',
      priceSyncMode: PriceSyncMode.yahoo,
      priceSyncSymbol: 'MSFT',
      logoUrl: buildStockLogoUrl('MSFT', 'foreign_stock'),
    ),
    AssetSearchSuggestion(
      symbol: 'O',
      displayName: 'Realty Income Corporation',
      assetType: 'foreign_stock',
      market: 'NYSE',
      currencyCode: 'USD',
      priceSyncMode: PriceSyncMode.yahoo,
      priceSyncSymbol: 'O',
      logoUrl: buildStockLogoUrl('O', 'foreign_stock'),
    ),
    const AssetSearchSuggestion(
      symbol: 'K-SET50',
      displayName: 'กองทุนเปิดเค เซ็ท 50',
      assetType: 'mutual_fund',
      market: 'KAsset',
      currencyCode: 'THB',
      priceSyncMode: PriceSyncMode.thaiMutualFund,
      priceSyncSymbol: 'K-SET50',
    ),
    const AssetSearchSuggestion(
      symbol: 'SCBS&P500',
      displayName: 'กองทุนเปิดไทยพาณิชย์ หุ้นยูเอส (SCBS&P500)',
      assetType: 'mutual_fund',
      market: 'SCBAM',
      currencyCode: 'THB',
      priceSyncMode: PriceSyncMode.thaiMutualFund,
      priceSyncSymbol: 'SCBS&P500',
    ),
    const AssetSearchSuggestion(
      symbol: 'BTC',
      displayName: 'Bitcoin',
      assetType: 'crypto',
      market: 'Binance',
      currencyCode: 'USD',
      priceSyncMode: PriceSyncMode.binance,
      priceSyncSymbol: 'BTCUSDT',
      logoUrl: 'https://assets.coingecko.com/coins/images/1/small/bitcoin.png',
    ),
    const AssetSearchSuggestion(
      symbol: 'ETH',
      displayName: 'Ethereum',
      assetType: 'crypto',
      market: 'Binance',
      currencyCode: 'USD',
      priceSyncMode: PriceSyncMode.binance,
      priceSyncSymbol: 'ETHUSDT',
      logoUrl: 'https://assets.coingecko.com/coins/images/279/small/ethereum.png',
    ),
    const AssetSearchSuggestion(
      symbol: 'SOL',
      displayName: 'Solana',
      assetType: 'crypto',
      market: 'Binance',
      currencyCode: 'USD',
      priceSyncMode: PriceSyncMode.binance,
      priceSyncSymbol: 'SOLUSDT',
      logoUrl: 'https://assets.coingecko.com/coins/images/4128/small/solana.png',
    ),
    const AssetSearchSuggestion(
      symbol: 'GOLD96.5',
      displayName: 'ทองคำแท่ง 96.5%',
      assetType: 'gold',
      market: 'สมาคมค้าทองคำ',
      currencyCode: 'THB',
      priceSyncMode: PriceSyncMode.goldTh965,
    ),
    const AssetSearchSuggestion(
      symbol: 'GOLD99.99',
      displayName: 'ทองคำแท่ง 99.99% (Spot)',
      assetType: 'gold',
      market: 'Gold Spot',
      currencyCode: 'USD',
      priceSyncMode: PriceSyncMode.goldSpotUsd,
    ),
  ];

  static List<AssetSearchSuggestion> searchPresets(
    String query, {
    String? assetTypeFilter,
  }) {
    final q = query.trim().toLowerCase();
    final filteredByType = assetTypeFilter == null || assetTypeFilter.isEmpty
        ? popularPresets
        : popularPresets.where((item) => item.assetType == assetTypeFilter);
    if (q.isEmpty) return filteredByType.toList();
    return filteredByType.where((item) {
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

      final priceSyncSym = quoteType == 'CRYPTOCURRENCY'
          ? '${displaySymbol}USDT'
          : rawSymbol.toUpperCase();

      results.add(AssetSearchSuggestion(
        symbol: displaySymbol,
        displayName: displayName.isEmpty ? displaySymbol : displayName,
        assetType: assetType,
        market: market,
        currencyCode: currencyCode,
        priceSyncMode: syncMode,
        priceSyncSymbol: priceSyncSym,
        logoUrl: buildStockLogoUrl(priceSyncSym, assetType),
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

  /// Searches local presets + Yahoo Finance + CoinGecko filtered optionally by [assetTypeFilter].
  static Future<List<AssetSearchSuggestion>> search(
    String query, {
    String? assetTypeFilter,
    http.Client? client,
  }) async {
    final q = query.trim();
    final localMatches = searchPresets(q, assetTypeFilter: assetTypeFilter);
    if (q.isEmpty || q.length < 2) return localMatches;

    // Gold & bonds rely on curated local presets / manual entries
    if (assetTypeFilter == 'gold' || assetTypeFilter == 'bond') {
      return localMatches;
    }

    final httpClient = client ?? http.Client();
    final ownsClient = client == null;

    try {
      final bool includeYahoo = assetTypeFilter == null || assetTypeFilter != 'crypto';
      final bool includeCoinGecko = assetTypeFilter == null || assetTypeFilter == 'crypto';

      final List<Future<List<AssetSearchSuggestion>>> tasks = [
        if (includeYahoo)
          _searchYahoo(
            httpClient,
            (assetTypeFilter == 'thai_stock' && !q.toUpperCase().endsWith('.BK'))
                ? '$q.BK'
                : q,
          )
        else
          Future.value(const []),
        if (includeYahoo && assetTypeFilter == 'thai_stock' && !q.toUpperCase().endsWith('.BK'))
          _searchYahoo(httpClient, q)
        else
          Future.value(const []),
        if (includeCoinGecko)
          _searchCoinGecko(httpClient, q)
        else
          Future.value(const []),
      ];

      final responses = await Future.wait(tasks);
      final merged = <String, AssetSearchSuggestion>{};

      for (final item in localMatches) {
        merged['${item.symbol}|${item.assetType}'] = item;
      }
      // CoinGecko entries (with official logos)
      for (final item in responses[2]) {
        if (assetTypeFilter != null && item.assetType != assetTypeFilter) continue;
        merged['${item.symbol}|${item.assetType}'] = item;
      }
      // Yahoo entries (specific .BK pass + generic pass)
      for (final list in [responses[0], responses[1]]) {
        for (final item in list) {
          if (assetTypeFilter != null && item.assetType != assetTypeFilter) continue;
          final key = '${item.symbol}|${item.assetType}';
          merged.putIfAbsent(key, () => item);
        }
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
