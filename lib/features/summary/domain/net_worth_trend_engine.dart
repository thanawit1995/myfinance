import 'package:decimal/decimal.dart';
import '../../../core/database/app_database.dart';

/// Timeframe options for the Net Worth Trend chart.
enum NetWorthRange {
  m6,
  y1,
  y2,
  all,
}

/// Snapshot of Assets, Liabilities, and Net Worth at the end of a given month.
/// All monetary values are stored strictly in integer satang (`int`).
class NetWorthMonthPoint {
  final int year;
  final int month;
  final DateTime asOfDate;
  final int cashSatang;
  final int investmentSatang;
  final int insuranceSavingsSatang;
  final int creditCardDebtSatang;
  final int longTermLiabilitiesSatang;

  const NetWorthMonthPoint({
    required this.year,
    required this.month,
    required this.asOfDate,
    required this.cashSatang,
    required this.investmentSatang,
    required this.insuranceSavingsSatang,
    required this.creditCardDebtSatang,
    required this.longTermLiabilitiesSatang,
  });

  int totalAssetsSatang({required bool includeInsurance}) {
    return cashSatang +
        investmentSatang +
        (includeInsurance ? insuranceSavingsSatang : 0);
  }

  int get totalLiabilitiesSatang =>
      creditCardDebtSatang + longTermLiabilitiesSatang;

  int netWorthSatang({required bool includeInsurance}) {
    return totalAssetsSatang(includeInsurance: includeInsurance) -
        totalLiabilitiesSatang;
  }
}

/// Complete historical Net Worth series + summary growth statistics.
class NetWorthTrendReport {
  final List<NetWorthMonthPoint> points;
  final bool includeInsuranceSavings;
  final int currentNetWorthSatang;
  final int currentAssetsSatang;
  final int currentLiabilitiesSatang;
  final int momDeltaSatang;
  final double momDeltaPercent;
  final int periodDeltaSatang;
  final double periodDeltaPercent;
  final int ytdDeltaSatang;
  final double ytdDeltaPercent;
  final int allTimeHighSatang;
  final DateTime? allTimeHighDate;
  final int averageMonthlyChangeSatang;

  const NetWorthTrendReport({
    required this.points,
    required this.includeInsuranceSavings,
    required this.currentNetWorthSatang,
    required this.currentAssetsSatang,
    required this.currentLiabilitiesSatang,
    required this.momDeltaSatang,
    required this.momDeltaPercent,
    required this.periodDeltaSatang,
    required this.periodDeltaPercent,
    required this.ytdDeltaSatang,
    required this.ytdDeltaPercent,
    required this.allTimeHighSatang,
    required this.allTimeHighDate,
    required this.averageMonthlyChangeSatang,
  });
}

/// Reconstructs end-of-month Net Worth history directly from the ledger,
/// investment lots/sales/prices, insurance savings policies, credit cards,
/// and long-term liabilities — with zero extra database tables required.
class NetWorthTrendEngine {
  NetWorthTrendEngine._();

  static final Decimal _hundred = Decimal.fromInt(100);

  /// Loads raw data from [db] and builds the Net Worth trend report for [range].
  static Future<NetWorthTrendReport> loadFromDatabase(
    AppDatabase db, {
    required NetWorthRange range,
    bool includeInsuranceSavings = true,
    DateTime? referenceNow,
  }) async {
    final accounts = await db.accountsDao.getActiveAccounts();
    final allTransactions = await (db.select(db.transactions)
          ..where((t) => t.deletedAt.isNull()))
        .get();
    final allLots = await (db.select(db.investmentLots)
          ..where((l) => l.deletedAt.isNull()))
        .get();
    final allSales = await (db.select(db.investmentSales)
          ..where((s) => s.deletedAt.isNull()))
        .get();
    final allPrices = await (db.select(db.assetPrices)
          ..where((p) => p.deletedAt.isNull()))
        .get();
    final allFxRates = await (db.select(db.fxRates)
          ..where((r) => r.deletedAt.isNull()))
        .get();
    final latestUsdRate = await db.accountsDao.getLatestUsdFxRate();
    final policies = await db.insuranceDao.getActivePolicies();
    final liabilities = await db.liabilitiesDao.getActiveLiabilities();

    return buildReport(
      range: range,
      includeInsuranceSavings: includeInsuranceSavings,
      accounts: accounts,
      transactions: allTransactions,
      lots: allLots,
      sales: allSales,
      assetPrices: allPrices,
      fxRates: allFxRates,
      fallbackUsdRate: latestUsdRate,
      policies: policies,
      liabilities: liabilities,
      referenceNow: referenceNow,
    );
  }

  /// Pure deterministic historical Net Worth reconstruction (easy to unit test).
  static NetWorthTrendReport buildReport({
    required NetWorthRange range,
    bool includeInsuranceSavings = true,
    required List<Account> accounts,
    required List<Transaction> transactions,
    required List<InvestmentLot> lots,
    required List<InvestmentSale> sales,
    required List<AssetPrice> assetPrices,
    required List<FxRate> fxRates,
    required Decimal fallbackUsdRate,
    required List<InsurancePolicy> policies,
    required List<Liability> liabilities,
    DateTime? referenceNow,
  }) {
    final now = referenceNow ?? DateTime.now();
    final activeAccounts =
        accounts.where((a) => a.deletedAt == null && a.isActive).toList();
    final activeTxs = transactions.where((t) => t.deletedAt == null).toList();
    final activeLots = lots.where((l) => l.deletedAt == null).toList();
    final activeSales = sales.where((s) => s.deletedAt == null).toList();
    final activePrices = assetPrices.where((p) => p.deletedAt == null).toList();
    final savingsPolicyIds = policies
        .where((p) =>
            p.deletedAt == null &&
            (p.insuranceType == 'savings' || p.insuranceType == 'endowment'))
        .map((p) => p.id)
        .toSet();
    final activeLongTermLiabilities = liabilities
        .where((l) =>
            l.deletedAt == null &&
            l.linkedAccountId == null &&
            l.liabilityType != 'credit_card')
        .toList();

    // Determine chronological month endpoints for the selected range
    final months = _resolveMonths(
      range: range,
      now: now,
      transactions: activeTxs,
      lots: activeLots,
    );

    // Pre-sort transactions, lots, sales, prices, and FX rates once (single-pass O(N + M))
    final sortedTxs = activeTxs.toList()
      ..sort((a, b) => a.transactionDate.toLocal().compareTo(b.transactionDate.toLocal()));

    final sortedLots = activeLots.toList()
      ..sort((a, b) => a.buyDate.toLocal().compareTo(b.buyDate.toLocal()));

    final sortedSales = activeSales.toList()
      ..sort((a, b) => a.sellDate.toLocal().compareTo(b.sellDate.toLocal()));

    final pricesByAsset = <String, List<AssetPrice>>{};
    for (final p in activePrices) {
      pricesByAsset.putIfAbsent(p.assetId, () => []).add(p);
    }
    for (final list in pricesByAsset.values) {
      list.sort((a, b) => a.priceDate.toLocal().compareTo(b.priceDate.toLocal()));
    }

    final fxByCurrency = <String, List<FxRate>>{};
    for (final r in fxRates) {
      if (r.deletedAt == null && r.targetCurrency == 'THB') {
        fxByCurrency.putIfAbsent(r.baseCurrency, () => []).add(r);
      }
    }
    for (final list in fxByCurrency.values) {
      list.sort((a, b) => a.effectiveDate.toLocal().compareTo(b.effectiveDate.toLocal()));
    }

    final accountById = {for (final a in activeAccounts) a.id: a};
    final nativeBalances = <String, int>{for (final a in activeAccounts) a.id: 0};

    // Pre-index debt repayments per liability ID so we know future repayments in O(1)
    final liabilityIdsByTxIndex = <int, List<String>>{};
    final futureDebtRepayments = <String, int>{
      for (final l in activeLongTermLiabilities) l.id: 0,
    };
    if (activeLongTermLiabilities.isNotEmpty) {
      for (var i = 0; i < sortedTxs.length; i++) {
        final tag = sortedTxs[i].tag;
        if (tag == null) continue;
        if (!tag.contains('debt_payment:') && !tag.contains('liability:')) continue;
        for (final liab in activeLongTermLiabilities) {
          if (tag.contains('debt_payment:${liab.id}') ||
              tag.contains('liability:${liab.id}')) {
            (liabilityIdsByTxIndex[i] ??= <String>[]).add(liab.id);
            futureDebtRepayments[liab.id] =
                (futureDebtRepayments[liab.id] ?? 0) + sortedTxs[i].amountThbSatang;
          }
        }
      }
    }

    // Pre-compute lot metadata and track remaining quantity monotonically across sales
    final lotOriginalQty = <String, Decimal>{};
    final lotRemainingQty = <String, Decimal>{};
    final lotCostBasis = <String, int>{};
    for (final lot in sortedLots) {
      final origQty = Decimal.tryParse(lot.quantity) ?? Decimal.zero;
      lotOriginalQty[lot.id] = origQty;
      lotRemainingQty[lot.id] = origQty;
      lotCostBasis[lot.id] = lot.totalCostThbSatang > 0
          ? lot.totalCostThbSatang
          : ((origQty * Decimal.fromInt(lot.costPerUnitThbSatang))
                  .round()
                  .toBigInt()
                  .toInt() +
              lot.feeThbSatang);
    }

    // Monotonic cursors
    int txCursor = 0;
    int lotCursor = 0;
    int saleCursor = 0;
    int insuranceSavingsSatang = 0;
    final activeLotsSoFar = <InvestmentLot>[];
    final priceCursorByAsset = <String, int>{};
    final latestPriceRowByAsset = <String, AssetPrice>{};
    final fxCursorByCurrency = <String, int>{};
    final latestFxByCurrency = <String, Decimal>{};

    final points = <NetWorthMonthPoint>[];
    for (final ym in months) {
      final isCurrentMonth = ym.$1 == now.year && ym.$2 == now.month;
      final asOfDate = isCurrentMonth
          ? DateTime(now.year, now.month, now.day, 23, 59, 59, 999)
          : DateTime(ym.$1, ym.$2 + 1, 0, 23, 59, 59, 999);

      // 1. Advance transaction cursor monotonically
      while (txCursor < sortedTxs.length &&
          !sortedTxs[txCursor].transactionDate.toLocal().isAfter(asOfDate)) {
        final t = sortedTxs[txCursor];

        // Subtract this transaction from future debt repayments (now <= asOfDate)
        final matchedLiabIds = liabilityIdsByTxIndex[txCursor];
        if (matchedLiabIds != null) {
          for (final lid in matchedLiabIds) {
            futureDebtRepayments[lid] =
                (futureDebtRepayments[lid] ?? 0) - t.amountThbSatang;
          }
        }

        // Track savings insurance premiums paid up to asOfDate
        if (savingsPolicyIds.isNotEmpty &&
            t.transactionType == 'expense' &&
            t.tag != null &&
            t.tag!.contains('policy:')) {
          for (final pid in savingsPolicyIds) {
            if (t.tag!.contains('policy:$pid')) {
              insuranceSavingsSatang += t.amountThbSatang;
              break;
            }
          }
        }

        final srcAcc =
            t.sourceAccountId != null ? accountById[t.sourceAccountId!] : null;
        if (srcAcc != null) {
          final isForeign = srcAcc.currencyCode != 'THB';
          final amount = isForeign ? t.amountOriginalSatang : t.amountThbSatang;
          final fee = isForeign ? 0 : t.feeThbSatang;

          if (t.transactionType == 'income') {
            if (t.isCleared) {
              int wht = 0;
              if (t.withholdingTaxSatang > 0) {
                if (!isForeign) {
                  wht = t.withholdingTaxSatang;
                } else {
                  final fx = Decimal.tryParse(t.fxRate);
                  if (fx != null && fx > Decimal.zero) {
                    wht = (Decimal.fromInt(t.withholdingTaxSatang) / fx)
                        .toDecimal(scaleOnInfinitePrecision: 10)
                        .round()
                        .toBigInt()
                        .toInt();
                  }
                }
              }
              nativeBalances[srcAcc.id] =
                  (nativeBalances[srcAcc.id] ?? 0) + (amount - wht);
            }
          } else if (t.transactionType == 'expense' ||
              t.transactionType == 'transfer' ||
              t.transactionType == 'invest_buy') {
            nativeBalances[srcAcc.id] =
                (nativeBalances[srcAcc.id] ?? 0) - (amount + fee);
          }
        }

        final dstAcc = t.destinationAccountId != null
            ? accountById[t.destinationAccountId!]
            : null;
        if (dstAcc != null) {
          final isForeign = dstAcc.currencyCode != 'THB';
          final amount = isForeign ? t.amountOriginalSatang : t.amountThbSatang;

          if (t.transactionType == 'transfer' ||
              t.transactionType == 'invest_sell') {
            nativeBalances[dstAcc.id] = (nativeBalances[dstAcc.id] ?? 0) + amount;
          } else if (t.transactionType == 'income' &&
              (t.sourceAccountId == null || t.sourceAccountId!.isEmpty) &&
              t.isCleared) {
            int wht = 0;
            if (t.withholdingTaxSatang > 0) {
              if (!isForeign) {
                wht = t.withholdingTaxSatang;
              } else {
                final fx = Decimal.tryParse(t.fxRate);
                if (fx != null && fx > Decimal.zero) {
                  wht = (Decimal.fromInt(t.withholdingTaxSatang) / fx)
                      .toDecimal(scaleOnInfinitePrecision: 10)
                      .round()
                      .toBigInt()
                      .toInt();
                }
              }
            }
            nativeBalances[dstAcc.id] =
                (nativeBalances[dstAcc.id] ?? 0) + (amount - wht);
          }
        }

        txCursor++;
      }

      // 2. Advance FX rate cursors and sum cash vs credit card debt
      int cashSatang = 0;
      int creditCardDebtSatang = 0;

      for (final acc in activeAccounts) {
        final nativeBal = nativeBalances[acc.id] ?? 0;
        int thbBal = nativeBal;
        if (acc.currencyCode != 'THB') {
          final fxList = fxByCurrency[acc.currencyCode];
          if (fxList != null) {
            var idx = fxCursorByCurrency[acc.currencyCode] ?? 0;
            while (idx < fxList.length &&
                !fxList[idx].effectiveDate.toLocal().isAfter(asOfDate)) {
              final parsed = Decimal.tryParse(fxList[idx].rate);
              if (parsed != null && parsed > Decimal.zero) {
                latestFxByCurrency[acc.currencyCode] = parsed;
              }
              idx++;
            }
            fxCursorByCurrency[acc.currencyCode] = idx;
          }
          final rate = latestFxByCurrency[acc.currencyCode] ??
              (acc.currencyCode == 'USD' ? fallbackUsdRate : Decimal.one);
          thbBal = (Decimal.fromInt(nativeBal) * rate).round().toBigInt().toInt();
        }

        if (acc.accountType == 'credit_card') {
          if (thbBal < 0) {
            creditCardDebtSatang += thbBal.abs();
          }
        } else {
          cashSatang += thbBal;
        }
      }

      // 3. Advance lot & sale cursors monotonically and value investment portfolio
      while (lotCursor < sortedLots.length &&
          !sortedLots[lotCursor].buyDate.toLocal().isAfter(asOfDate)) {
        activeLotsSoFar.add(sortedLots[lotCursor]);
        lotCursor++;
      }
      while (saleCursor < sortedSales.length &&
          !sortedSales[saleCursor].sellDate.toLocal().isAfter(asOfDate)) {
        final s = sortedSales[saleCursor];
        if (lotRemainingQty.containsKey(s.lotId)) {
          final sold = Decimal.tryParse(s.quantitySold) ?? Decimal.zero;
          lotRemainingQty[s.lotId] = lotRemainingQty[s.lotId]! - sold;
        }
        saleCursor++;
      }

      int investmentSatang = 0;
      for (final lot in activeLotsSoFar) {
        final originalQty = lotOriginalQty[lot.id]!;
        if (originalQty <= Decimal.zero) continue;

        final remainingQty = lotRemainingQty[lot.id]!;
        if (remainingQty <= Decimal.zero) continue;

        // Advance asset price cursor for this asset
        final priceList = pricesByAsset[lot.assetId];
        if (priceList != null) {
          var pIdx = priceCursorByAsset[lot.assetId] ?? 0;
          while (pIdx < priceList.length &&
              !priceList[pIdx].priceDate.toLocal().isAfter(asOfDate)) {
            latestPriceRowByAsset[lot.assetId] = priceList[pIdx];
            pIdx++;
          }
          priceCursorByAsset[lot.assetId] = pIdx;
        }

        final pricePerUnitThb = _extractPriceThb(latestPriceRowByAsset[lot.assetId]);

        if (pricePerUnitThb != null && pricePerUnitThb > Decimal.zero) {
          investmentSatang +=
              (remainingQty * pricePerUnitThb * _hundred).round().toBigInt().toInt();
        } else {
          final lotTotalCostSatang = lotCostBasis[lot.id]!;
          final ratio = (remainingQty / originalQty)
              .toDecimal(scaleOnInfinitePrecision: 10);
          investmentSatang +=
              (Decimal.fromInt(lotTotalCostSatang) * ratio).round().toBigInt().toInt();
        }
      }

      // 4. Long-term liabilities active as of asOfDate
      int longTermLiabilitiesSatang = 0;
      for (final liab in activeLongTermLiabilities) {
        if (liab.createdAt.toLocal().isAfter(asOfDate)) continue;
        final principal =
            liab.remainingPrincipalSatang + (futureDebtRepayments[liab.id] ?? 0);
        if (principal > 0) {
          longTermLiabilitiesSatang += principal;
        }
      }

      points.add(NetWorthMonthPoint(
        year: ym.$1,
        month: ym.$2,
        asOfDate: asOfDate,
        cashSatang: cashSatang,
        investmentSatang: investmentSatang,
        insuranceSavingsSatang: insuranceSavingsSatang,
        creditCardDebtSatang: creditCardDebtSatang,
        longTermLiabilitiesSatang: longTermLiabilitiesSatang,
      ));
    }

    return _summarizePoints(
      points: points,
      includeInsuranceSavings: includeInsuranceSavings,
      now: now,
    );
  }

  static Decimal? _extractPriceThb(AssetPrice? latest) {
    if (latest == null) return null;
    if (latest.marketPriceThb != null && latest.marketPriceThb!.trim().isNotEmpty) {
      final exact = Decimal.tryParse(latest.marketPriceThb!.trim());
      if (exact != null && exact > Decimal.zero) return exact;
    }
    if (latest.marketPriceThbSatang > 0) {
      return (Decimal.fromInt(latest.marketPriceThbSatang) / _hundred)
          .toDecimal(scaleOnInfinitePrecision: 8);
    }
    return null;
  }

  static List<(int, int)> _resolveMonths({
    required NetWorthRange range,
    required DateTime now,
    required List<Transaction> transactions,
    required List<InvestmentLot> lots,
  }) {
    final int monthCount;
    switch (range) {
      case NetWorthRange.m6:
        monthCount = 6;
        break;
      case NetWorthRange.y1:
        monthCount = 12;
        break;
      case NetWorthRange.y2:
        monthCount = 24;
        break;
      case NetWorthRange.all:
        DateTime? earliest;
        for (final tx in transactions) {
          final d = tx.transactionDate.toLocal();
          if (earliest == null || d.isBefore(earliest)) earliest = d;
        }
        for (final lot in lots) {
          final d = lot.buyDate.toLocal();
          if (earliest == null || d.isBefore(earliest)) earliest = d;
        }
        if (earliest == null) {
          monthCount = 6;
        } else {
          final diffMonths =
              (now.year - earliest.year) * 12 + (now.month - earliest.month) + 1;
          monthCount = diffMonths.clamp(2, 60);
        }
        break;
    }

    final result = <(int, int)>[];
    for (int i = monthCount - 1; i >= 0; i--) {
      final dt = DateTime(now.year, now.month - i, 1);
      result.add((dt.year, dt.month));
    }
    return result;
  }

  static NetWorthTrendReport _summarizePoints({
    required List<NetWorthMonthPoint> points,
    required bool includeInsuranceSavings,
    required DateTime now,
  }) {
    if (points.isEmpty) {
      return NetWorthTrendReport(
        points: const [],
        includeInsuranceSavings: includeInsuranceSavings,
        currentNetWorthSatang: 0,
        currentAssetsSatang: 0,
        currentLiabilitiesSatang: 0,
        momDeltaSatang: 0,
        momDeltaPercent: 0,
        periodDeltaSatang: 0,
        periodDeltaPercent: 0,
        ytdDeltaSatang: 0,
        ytdDeltaPercent: 0,
        allTimeHighSatang: 0,
        allTimeHighDate: null,
        averageMonthlyChangeSatang: 0,
      );
    }

    final latest = points.last;
    final first = points.first;
    final currentNw =
        latest.netWorthSatang(includeInsurance: includeInsuranceSavings);
    final currentAssets =
        latest.totalAssetsSatang(includeInsurance: includeInsuranceSavings);
    final currentLiabilities = latest.totalLiabilitiesSatang;

    // MoM
    int momDelta = 0;
    double momPct = 0.0;
    if (points.length >= 2) {
      final prevNw = points[points.length - 2]
          .netWorthSatang(includeInsurance: includeInsuranceSavings);
      momDelta = currentNw - prevNw;
      momPct = _safePercent(momDelta, prevNw);
    }

    // Period delta (first -> latest)
    final firstNw =
        first.netWorthSatang(includeInsurance: includeInsuranceSavings);
    final periodDelta = currentNw - firstNw;
    final periodPct = _safePercent(periodDelta, firstNw);

    // YTD baseline: Dec of previous year if present, otherwise first point in current year
    NetWorthMonthPoint? ytdBase;
    for (final p in points) {
      if (p.year == now.year - 1 && p.month == 12) {
        ytdBase = p;
        break;
      }
    }
    ytdBase ??= points.where((p) => p.year == now.year).firstOrNull ?? first;
    final ytdBaseNw =
        ytdBase.netWorthSatang(includeInsurance: includeInsuranceSavings);
    final ytdDelta = currentNw - ytdBaseNw;
    final ytdPct = _safePercent(ytdDelta, ytdBaseNw);

    // All-time high in selected window
    int ath = currentNw;
    DateTime athDate = latest.asOfDate;
    for (final p in points) {
      final nw = p.netWorthSatang(includeInsurance: includeInsuranceSavings);
      if (nw > ath) {
        ath = nw;
        athDate = p.asOfDate;
      }
    }

    final stepCount = points.length > 1 ? points.length - 1 : 1;
    final avgMonthly = periodDelta ~/ stepCount;

    return NetWorthTrendReport(
      points: points,
      includeInsuranceSavings: includeInsuranceSavings,
      currentNetWorthSatang: currentNw,
      currentAssetsSatang: currentAssets,
      currentLiabilitiesSatang: currentLiabilities,
      momDeltaSatang: momDelta,
      momDeltaPercent: momPct,
      periodDeltaSatang: periodDelta,
      periodDeltaPercent: periodPct,
      ytdDeltaSatang: ytdDelta,
      ytdDeltaPercent: ytdPct,
      allTimeHighSatang: ath,
      allTimeHighDate: athDate,
      averageMonthlyChangeSatang: avgMonthly,
    );
  }

  static double _safePercent(int deltaSatang, int baseSatang) {
    if (baseSatang == 0) return 0.0;
    return (deltaSatang / baseSatang.abs()) * 100.0;
  }

  /// Compact Y-axis label formatter (e.g. `1.2M`, `250k`, `-50k`, `0`).
  static String formatAxisCompact(int satang) {
    final isNeg = satang < 0;
    final absBaht = (satang.abs() + 50) ~/ 100;
    final prefix = isNeg ? '-' : '';
    if (absBaht >= 1000000) {
      final tenths = (absBaht + 50000) ~/ 100000;
      final w = tenths ~/ 10;
      final d = tenths % 10;
      return d == 0 || w >= 100 ? '$prefix${w}M' : '$prefix$w.${d}M';
    }
    if (absBaht >= 1000) {
      final tenths = (absBaht + 50) ~/ 100;
      final w = tenths ~/ 10;
      final d = tenths % 10;
      return d == 0 || w >= 10 ? '$prefix${w}k' : '$prefix$w.${d}k';
    }
    return '$prefix$absBaht';
  }
}
