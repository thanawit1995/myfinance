import 'dart:convert';
import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;
import 'package:uuid/uuid.dart';
import '../app_database.dart';
import '../tables/all_tables.dart';
import '../../../features/investments/domain/fifo_engine.dart';
import '../../../features/investments/domain/market_price_config.dart';
import '../../../features/tax/domain/tax_saving_fund_classifier.dart';

part 'investments_dao.g.dart';

class PortfolioAssetHolding {
  final Asset asset;
  final Decimal totalQuantity;
  final int totalCostThbSatang;
  final int currentPriceOriginalSatang;
  final Decimal? currentPriceOriginal;
  final Decimal? previousPriceOriginal;
  final DateTime? previousPriceDate;
  final DateTime? currentPriceDate;
  final Decimal currentFxRate;
  final int currentPriceThbSatang;
  final int currentValueThbSatang;
  final int unrealizedPriceGainLossThbSatang;
  final int unrealizedFxGainLossThbSatang;
  final int totalUnrealizedGainLossThbSatang;

  const PortfolioAssetHolding({
    required this.asset,
    required this.totalQuantity,
    required this.totalCostThbSatang,
    required this.currentPriceOriginalSatang,
    this.currentPriceOriginal,
    this.previousPriceOriginal,
    this.previousPriceDate,
    this.currentPriceDate,
    required this.currentFxRate,
    required this.currentPriceThbSatang,
    required this.currentValueThbSatang,
    required this.unrealizedPriceGainLossThbSatang,
    required this.unrealizedFxGainLossThbSatang,
    required this.totalUnrealizedGainLossThbSatang,
  });
}

class PortfolioSummary {
  final int totalValueThbSatang;
  final int totalCostThbSatang;
  final int totalUnrealizedPriceGainLossThbSatang;
  final int totalUnrealizedFxGainLossThbSatang;
  final int totalUnrealizedGainLossThbSatang;
  final List<PortfolioAssetHolding> holdings;
  final List<Asset> uninvestedAssets;

  const PortfolioSummary({
    required this.totalValueThbSatang,
    required this.totalCostThbSatang,
    required this.totalUnrealizedPriceGainLossThbSatang,
    required this.totalUnrealizedFxGainLossThbSatang,
    required this.totalUnrealizedGainLossThbSatang,
    required this.holdings,
    this.uninvestedAssets = const [],
  });
}

class RealizedGainLossAssetSummary {
  final Asset asset;
  final Decimal quantitySold;
  final Decimal quantityBought;
  final Decimal netQuantity;
  final int totalCostThbSatang; // ต้นทุน/เงินต้นของหุ้นที่ขาย
  final int totalSellPriceThbSatang; // มูลค่าขายรวม
  final int realizedGainLossThbSatang; // กำไร/ขาดทุนสุทธิ
  final int priceGainLossThbSatang; // กำไรจากราคา
  final int fxGainLossThbSatang; // กำไรจากอัตราแลกเปลี่ยน
  final int feeThbSatang;
  final int totalBuyCostThbSatang; // เงินต้นที่ซื้อใหม่ในปีนั้น

  const RealizedGainLossAssetSummary({
    required this.asset,
    required this.quantitySold,
    required this.quantityBought,
    required this.netQuantity,
    required this.totalCostThbSatang,
    required this.totalSellPriceThbSatang,
    required this.realizedGainLossThbSatang,
    required this.priceGainLossThbSatang,
    required this.fxGainLossThbSatang,
    required this.feeThbSatang,
    required this.totalBuyCostThbSatang,
  });
}

class RealizedGainLossYearSummary {
  final int year;
  final int totalRealizedGainLossThbSatang;
  final int totalPriceGainLossThbSatang;
  final int totalFxGainLossThbSatang;
  final int totalFeeThbSatang;
  final int totalCostThbSatang; // เงินต้นทั้งหมดของหุ้นที่ขายในปีนั้น
  final int totalSellPriceThbSatang; // ยอดขายรวมทั้งหมดในปีนั้น
  final int totalBuyCostThbSatang; // เงินต้นทั้งหมดที่ซื้อใหม่ในปีนั้น
  final List<RealizedGainLossAssetSummary> assetSummaries;

  const RealizedGainLossYearSummary({
    required this.year,
    required this.totalRealizedGainLossThbSatang,
    required this.totalPriceGainLossThbSatang,
    required this.totalFxGainLossThbSatang,
    required this.totalFeeThbSatang,
    this.totalCostThbSatang = 0,
    this.totalSellPriceThbSatang = 0,
    this.totalBuyCostThbSatang = 0,
    this.assetSummaries = const [],
  });
}

class InvestmentTradeRecord {
  final String id;
  final DateTime tradeDate;
  final String tradeType; // 'buy' or 'sell'
  final Asset? asset;
  final Decimal quantity;
  final int priceOriginalSatang;
  final Decimal? pricePerUnitOriginal;
  final String currencyCode;
  final Decimal fxRate;
  final int totalThbSatang;
  final int feeThbSatang;
  final int? costThbSatang;
  final int? realizedGainLossThbSatang;
  final String? accountName;
  final String? note;

  const InvestmentTradeRecord({
    required this.id,
    required this.tradeDate,
    required this.tradeType,
    this.asset,
    required this.quantity,
    required this.priceOriginalSatang,
    this.pricePerUnitOriginal,
    required this.currencyCode,
    required this.fxRate,
    required this.totalThbSatang,
    required this.feeThbSatang,
    this.costThbSatang,
    this.realizedGainLossThbSatang,
    this.accountName,
    this.note,
  });
}

class InvestmentIncomeRecord {
  final String id;
  final String transactionId;
  final String assetId;
  final Asset? asset;
  final String? accountId;
  final String? accountName;
  final String incomeType; // dividend, interest, bond_coupon, other
  final DateTime incomeDate;
  final int grossAmountOriginalSatang;
  final String currencyCode;
  final Decimal fxRate;
  final int grossAmountThbSatang;
  final int withholdingTaxThbSatang;
  final int dividendTaxCreditSatang;
  final int netAmountThbSatang;
  final bool isForeignIncome;
  final String? note;

  const InvestmentIncomeRecord({
    required this.id,
    required this.transactionId,
    required this.assetId,
    this.asset,
    this.accountId,
    this.accountName,
    required this.incomeType,
    required this.incomeDate,
    required this.grossAmountOriginalSatang,
    required this.currencyCode,
    required this.fxRate,
    required this.grossAmountThbSatang,
    required this.withholdingTaxThbSatang,
    required this.dividendTaxCreditSatang,
    required this.netAmountThbSatang,
    required this.isForeignIncome,
    this.note,
  });
}

@DriftAccessor(tables: [
  Assets,
  InvestmentLots,
  InvestmentSales,
  AssetPrices,
  InvestmentIncomes,
  Transactions,
  FxRates,
  Currencies,
  Accounts,
  AuditLogs,
  InvestmentPortfolios,
])
class InvestmentsDao extends DatabaseAccessor<AppDatabase> with _$InvestmentsDaoMixin {
  InvestmentsDao(super.db);

  // ─── Custom Portfolios (พอร์ตการลงทุนที่ผู้ใช้สร้างเอง) ───
  Future<List<InvestmentPortfolio>> getAllPortfolios() async {
    return (select(investmentPortfolios)
          ..where((p) => p.deletedAt.isNull())
          ..orderBy([(p) => OrderingTerm.asc(p.createdAt)]))
        .get();
  }

  Future<InvestmentPortfolio?> getPortfolioById(String id) async {
    return (select(investmentPortfolios)
          ..where((p) => p.id.equals(id) & p.deletedAt.isNull()))
        .getSingleOrNull();
  }

  Future<void> createPortfolio({
    required String name,
    String? description,
    String? color,
    bool isDefault = false,
  }) async {
    final now = DateTime.now();
    await into(investmentPortfolios).insert(
      InvestmentPortfoliosCompanion.insert(
        id: const Uuid().v4(),
        name: name,
        description: Value(description),
        color: Value(color),
        isDefault: Value(isDefault),
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  Future<void> updatePortfolio({
    required String id,
    required String name,
    String? description,
    String? color,
  }) async {
    await (update(investmentPortfolios)..where((p) => p.id.equals(id))).write(
      InvestmentPortfoliosCompanion(
        name: Value(name),
        description: Value(description),
        color: Value(color),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<void> deletePortfolio(String id) async {
    final now = DateTime.now();
    // Unassign assets first (update updatedAt so sync pushes unassignment)
    await (update(assets)..where((a) => a.portfolioId.equals(id))).write(
      AssetsCompanion(
        portfolioId: const Value(null),
        updatedAt: Value(now),
      ),
    );
    // Soft delete portfolio
    await (update(investmentPortfolios)..where((p) => p.id.equals(id))).write(
      InvestmentPortfoliosCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
      ),
    );
  }

  Future<void> setAssetPortfolio(String assetId, String? portfolioId) async {
    await (update(assets)..where((a) => a.id.equals(assetId))).write(
      AssetsCompanion(
        portfolioId: Value(portfolioId),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  static const _uuid = Uuid();

  // -------------------------------------------------------------
  // 1. ASSETS REGISTRY CRUD
  // -------------------------------------------------------------

  Stream<List<Asset>> watchAssets() {
    return (select(assets)
          ..where((a) => a.deletedAt.isNull())
          ..orderBy([(a) => OrderingTerm.asc(a.symbol)]))
        .watch();
  }

  Future<List<Asset>> getAssets() {
    return (select(assets)
          ..where((a) => a.deletedAt.isNull())
          ..orderBy([(a) => OrderingTerm.asc(a.symbol)]))
        .get();
  }

  Future<Asset?> getAssetById(String id) {
    return (select(assets)..where((a) => a.id.equals(id))).getSingleOrNull();
  }

  Future<int> createAsset(AssetsCompanion entry) async {
    final now = DateTime.now();
    final result = await into(assets).insert(entry);

    await into(auditLogs).insert(
      AuditLogsCompanion.insert(
        id: _uuid.v4(),
        entityTable: 'assets',
        entityId: entry.id.value,
        action: 'CREATE',
        afterDataJson: Value(jsonEncode({
          'id': entry.id.value,
          'symbol': entry.symbol.value,
          'name': entry.name.value,
          'assetType': entry.assetType.value,
        })),
        changeTimestamp: now,
        createdAt: now,
        updatedAt: now,
      ),
    );

    return result;
  }

  Future<bool> updateAsset(AssetsCompanion entry) async {
    final before = await getAssetById(entry.id.value);
    if (before == null) return false;

    final now = DateTime.now();
    final count = await (update(assets)..where((a) => a.id.equals(entry.id.value))).write(entry);

    if (count > 0) {
      await into(auditLogs).insert(
        AuditLogsCompanion.insert(
          id: _uuid.v4(),
          entityTable: 'assets',
          entityId: entry.id.value,
          action: 'UPDATE',
          beforeDataJson: Value(jsonEncode({
            'symbol': before.symbol,
            'name': before.name,
            'assetType': before.assetType,
          })),
          afterDataJson: Value(jsonEncode({
            'symbol': entry.symbol.present ? entry.symbol.value : before.symbol,
            'name': entry.name.present ? entry.name.value : before.name,
          })),
          changeTimestamp: now,
          createdAt: now,
          updatedAt: now,
        ),
      );
    }
    return count > 0;
  }

  Future<bool> softDeleteAsset(String id) async {
    final now = DateTime.now();
    final count = await (update(assets)..where((a) => a.id.equals(id))).write(
      AssetsCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
      ),
    );
    return count > 0;
  }

  /// Returns all soft-deleted assets currently in the trash bin.
  Future<List<Asset>> getDeletedAssets() {
    return (select(assets)
          ..where((a) => a.deletedAt.isNotNull())
          ..orderBy([(a) => OrderingTerm.desc(a.deletedAt)]))
        .get();
  }

  /// Restores a soft-deleted asset from the trash bin.
  Future<bool> restoreAsset(String id) async {
    final now = DateTime.now();
    final count = await (update(assets)..where((a) => a.id.equals(id))).write(
      AssetsCompanion(
        deletedAt: const Value(null),
        updatedAt: Value(now),
      ),
    );
    return count > 0;
  }

  /// Permanently deletes an asset and its associated prices, incomes, sales, lots, and linked transactions (Hard Delete).
  Future<void> permanentlyDeleteAsset(String assetId) async {
    await transaction(() async {
      // 1. Delete associated asset prices
      await (delete(assetPrices)..where((p) => p.assetId.equals(assetId))).go();

      // 2. Delete associated investment incomes
      await (delete(investmentIncomes)..where((i) => i.assetId.equals(assetId))).go();

      // 3. Find all lots for asset and delete associated sales first
      final lots = await (select(investmentLots)..where((l) => l.assetId.equals(assetId))).get();
      final lotIds = lots.map((l) => l.id).toList();
      if (lotIds.isNotEmpty) {
        await (delete(investmentSales)..where((s) => s.lotId.isIn(lotIds))).go();
      }

      // 4. Delete lots
      await (delete(investmentLots)..where((l) => l.assetId.equals(assetId))).go();

      // 5. Detach or remove FK references in transactions so deleting the asset never violates FK
      await (update(transactions)..where((t) => t.assetId.equals(assetId))).write(
        const TransactionsCompanion(assetId: Value(null)),
      );

      // 6. Delete asset
      await (delete(assets)..where((a) => a.id.equals(assetId))).go();
    });
  }

  /// Cleans up any assets that have been in the trash for more than 30 days.
  Future<int> cleanupExpiredDeletedAssets() async {
    final cutoff = DateTime.now().subtract(const Duration(days: 30));
    final expired = await (select(assets)..where((a) => a.deletedAt.isSmallerOrEqualValue(cutoff))).get();

    for (final asset in expired) {
      await permanentlyDeleteAsset(asset.id);
    }
    return expired.length;
  }

  Future<List<InvestmentSale>> getSalesForLot(String lotId) {
    return (select(investmentSales)
          ..where((s) => s.lotId.equals(lotId) & s.deletedAt.isNull())
          ..orderBy([(s) => OrderingTerm.asc(s.sellDate)]))
        .get();
  }

  // -------------------------------------------------------------
  // 2. BUY TRADE
  // -------------------------------------------------------------

  Future<String> recordBuyTrade({
    required String assetId,
    required String accountId,
    required DateTime tradeDate,
    required Decimal quantity,
    required int priceOriginalSatang,
    Decimal? pricePerUnitOriginal,
    required String currencyCode,
    required Decimal fxRate,
    required int feeThbSatang,
    String? note,
    String? importBatchId,
  }) async {
    final now = DateTime.now();
    final txId = _uuid.v4();
    final lotId = _uuid.v4();

    final asset = await getAssetById(assetId);
    final symbol = asset?.symbol ?? 'ASSET';

    final totalCostThbSatang = FifoEngine.calculateBuyTotalCostThbSatang(
      quantity: quantity,
      costPerUnitOriginalSatang: priceOriginalSatang,
      pricePerUnitOriginal: pricePerUnitOriginal,
      fxRate: fxRate,
      feeThbSatang: feeThbSatang,
    );

    final Decimal unitPriceOriginal = pricePerUnitOriginal ??
        (Decimal.fromInt(priceOriginalSatang) * Decimal.parse('0.01'));
    final Decimal unitPriceThb = unitPriceOriginal * fxRate;

    final costPerUnitThbSatang = (unitPriceThb * Decimal.fromInt(100)).round().toBigInt().toInt();
    final effectivePriceOriginalSatang = (unitPriceOriginal * Decimal.fromInt(100)).round().toBigInt().toInt();

    final amountOriginalSatang = (quantity * unitPriceOriginal * Decimal.fromInt(100)).round().toBigInt().toInt();
    final amountThbSatang = (Decimal.fromInt(amountOriginalSatang) * fxRate).round().toBigInt().toInt();

    // 1-4. Insert FX Rate, Transaction, Investment Lot, and Audit Log atomically
    await transaction(() async {
      // 1. Record FX Rate if not THB
      if (currencyCode != 'THB' && fxRate != Decimal.one) {
        await into(fxRates).insert(
          FxRatesCompanion.insert(
            id: _uuid.v4(),
            baseCurrency: currencyCode,
            targetCurrency: 'THB',
            rate: fxRate.toString(),
            effectiveDate: tradeDate,
            note: Value('Auto-recorded from BUY $symbol trade'),
            createdAt: now,
            updatedAt: now,
          ),
          mode: InsertMode.insertOrIgnore,
        );
      }

      // 2. Record Transaction in ledger (expense from sourceAccountId)
      final investmentCategory = await attachedDatabase.categoriesDao.getOrCreateInvestmentExpenseCategory();

      await into(transactions).insert(
        TransactionsCompanion.insert(
          id: txId,
          importBatchId: Value(importBatchId),
          transactionType: 'expense',
          categoryId: Value(investmentCategory.id),
          assetId: Value(assetId),
          amountOriginalSatang: amountOriginalSatang,
          currencyCode: currencyCode,
          fxRate: Value(fxRate.toString()),
          amountThbSatang: amountThbSatang,
          feeThbSatang: Value(feeThbSatang),
          sourceAccountId: Value(accountId),
          transactionDate: tradeDate,
          note: Value(note ?? 'ซื้อ $symbol $quantity หน่วย @ $unitPriceOriginal $currencyCode'),
          tag: Value('investment_buy:$assetId'),
          createdAt: now,
          updatedAt: now,
        ),
      );

      // 3. Record Investment Lot
      await into(investmentLots).insert(
        InvestmentLotsCompanion.insert(
          id: lotId,
          assetId: assetId,
          buyTransactionId: txId,
          buyDate: tradeDate,
          quantity: quantity.toString(),
          remainingQuantity: quantity.toString(),
          costPerUnitOriginalSatang: effectivePriceOriginalSatang,
          fxRate: fxRate.toString(),
          costPerUnitThbSatang: costPerUnitThbSatang,
          pricePerUnitOriginal: Value(unitPriceOriginal.toString()),
          pricePerUnitThb: Value(unitPriceThb.toString()),
          feeThbSatang: feeThbSatang,
          totalCostThbSatang: Value(totalCostThbSatang),
          remainingCostThbSatang: Value(totalCostThbSatang),
          status: 'open',
          createdAt: now,
          updatedAt: now,
        ),
      );

      // 4. Audit Log
      await into(auditLogs).insert(
        AuditLogsCompanion.insert(
          id: _uuid.v4(),
          entityTable: 'investment_lots',
          entityId: lotId,
          action: 'CREATE_BUY_LOT',
          afterDataJson: Value(jsonEncode({
            'lotId': lotId,
            'assetId': assetId,
            'quantity': quantity.toString(),
            'priceOriginal': priceOriginalSatang,
            'fxRate': fxRate.toString(),
            'totalCostThb': totalCostThbSatang,
          })),
          changeTimestamp: now,
          createdAt: now,
          updatedAt: now,
        ),
      );
    });

    return lotId;
  }

  // -------------------------------------------------------------
  // 3. SELL TRADE (FIFO LOT CONSUMPTION)
  // -------------------------------------------------------------

  @visibleForTesting
  static Decimal? parseSellQuantityFromNote(String? note) {
    if (note == null || note.trim().isEmpty) return null;
    final thMatch = RegExp(r'ขาย\s+.+?\s+([0-9]+(?:\.[0-9]+)?)\s*หน่วย').firstMatch(note);
    if (thMatch != null) {
      final parsed = Decimal.tryParse(thMatch.group(1)!);
      if (parsed != null && parsed > Decimal.zero) return parsed;
    }
    final enMatch = RegExp(
      r'(?:sell|sold)\s+.+?\s+([0-9]+(?:\.[0-9]+)?)\s*units?',
      caseSensitive: false,
    ).firstMatch(note);
    if (enMatch != null) {
      final parsed = Decimal.tryParse(enMatch.group(1)!);
      if (parsed != null && parsed > Decimal.zero) return parsed;
    }
    return null;
  }

  /// Parses standard buy note `"ซื้อ <SYMBOL> <QTY> หน่วย @ <PRICE> <CUR>"`,
  /// including multi-word Thai mutual fund symbols such as `"KKP INRMF"`.
  @visibleForTesting
  static ({String symbol, Decimal qty, Decimal unitPrice, String? currency})? parseBuyNote(
    String? note,
  ) {
    if (note == null || note.trim().isEmpty) return null;
    final match = RegExp(
      r'ซื้อ\s+(.+?)\s+([0-9]+(?:\.[0-9]+)?)\s+หน่วย\s*@\s*([0-9]+(?:\.[0-9]+)?)(?:\s+([A-Z]{3}))?',
    ).firstMatch(note);
    if (match == null) return null;
    final symbol = match.group(1)?.trim() ?? '';
    final qty = Decimal.tryParse(match.group(2) ?? '');
    final unitPrice = Decimal.tryParse(match.group(3) ?? '');
    final currency = match.group(4)?.trim();
    if (symbol.isEmpty || qty == null || qty <= Decimal.zero || unitPrice == null || unitPrice <= Decimal.zero) {
      return null;
    }
    return (symbol: symbol, qty: qty, unitPrice: unitPrice, currency: currency);
  }

  /// Infers an asset's type when reconstructing a missing [Assets] row from a buy transaction.
  @visibleForTesting
  static String inferRecoveredAssetType({
    required String symbol,
    required String currencyCode,
  }) {
    final trimmed = symbol.trim();
    if (TaxSavingFundClassifier.detectFromMetadata(
          assetType: 'mutual_fund',
          symbol: trimmed,
          name: trimmed,
        ) !=
        null) {
      return 'mutual_fund';
    }
    if (currencyCode.toUpperCase() == 'THB' &&
        RegExp(
          r'^(K-|SCB|KKP[\s\-]|B-|KF|TMB|ONE-|ES-|ASP-|PRINCIPAL|LH|UOB|MFC|TISCO)',
          caseSensitive: false,
        ).hasMatch(trimmed) &&
        (trimmed.contains('-') || trimmed.contains(' '))) {
      return 'mutual_fund';
    }
    if (currencyCode.toUpperCase() == 'USD') {
      return 'foreign_stock';
    }
    return 'thai_stock';
  }

  @visibleForTesting
  static Decimal? parseUnitPriceFromNote(String? note) {
    if (note == null || note.trim().isEmpty) return null;
    final match = RegExp(r'@\s*(?:฿|\$|[A-Z]{3}\s*)?([0-9]+(?:\.[0-9]+)?)').firstMatch(note);
    if (match == null) return null;
    final parsed = Decimal.tryParse(match.group(1)!);
    return (parsed != null && parsed > Decimal.zero) ? parsed : null;
  }

  @visibleForTesting
  static Decimal resolveUnitSellPriceOriginal({
    required int amountOriginalSatang,
    required Decimal sellQuantity,
    Decimal? hintedUnitPrice,
  }) {
    if (sellQuantity <= Decimal.zero) return Decimal.zero;
    if (hintedUnitPrice != null && hintedUnitPrice > Decimal.zero) {
      final reconstructedSatang =
          (hintedUnitPrice * sellQuantity * Decimal.fromInt(100)).round().toBigInt().toInt();
      if ((reconstructedSatang - amountOriginalSatang).abs() <= 1) {
        return hintedUnitPrice;
      }
    }
    return (Decimal.fromInt(amountOriginalSatang) / (sellQuantity * Decimal.fromInt(100)))
        .toDecimal(scaleOnInfinitePrecision: 8);
  }

  Future<FifoSellResult> recordSellTrade({
    required String assetId,
    required String accountId,
    required DateTime tradeDate,
    required Decimal quantity,
    required int priceOriginalSatang,
    Decimal? pricePerUnitOriginal,
    required String currencyCode,
    required Decimal fxRate,
    required int feeThbSatang,
    String? note,
  }) async {
    final now = DateTime.now();
    final txId = _uuid.v4();

    final asset = await getAssetById(assetId);
    final symbol = asset?.symbol ?? 'ASSET';

    final Decimal unitSellPrice = pricePerUnitOriginal ??
        (Decimal.fromInt(priceOriginalSatang) * Decimal.parse('0.01'));

    // 1. Fetch open lots for asset
    final lotRows = await (select(investmentLots)
          ..where((l) =>
              l.assetId.equals(assetId) &
              l.deletedAt.isNull() &
              l.status.isNotValue('closed'))
          ..orderBy([
            (l) => OrderingTerm.asc(l.buyDate),
            (l) => OrderingTerm.asc(l.createdAt),
            (l) => OrderingTerm.asc(l.id),
          ]))
        .get();

    final openLots = lotRows.map((r) {
      return LotState(
        id: r.id,
        assetId: r.assetId,
        buyDate: r.buyDate,
        createdAt: r.createdAt,
        quantity: Decimal.parse(r.quantity),
        remainingQuantity: Decimal.parse(r.remainingQuantity),
        costPerUnitOriginalSatang: r.costPerUnitOriginalSatang,
        pricePerUnitOriginal: r.pricePerUnitOriginal != null ? Decimal.tryParse(r.pricePerUnitOriginal!) : null,
        fxRate: Decimal.parse(r.fxRate),
        costPerUnitThbSatang: r.costPerUnitThbSatang,
        feeThbSatang: r.feeThbSatang,
        totalCostThbSatang: r.totalCostThbSatang,
        remainingCostThbSatang: r.remainingCostThbSatang,
        status: r.status,
      );
    }).toList();

    // 2. Process FIFO Sell
    final sellResult = FifoEngine.processSell(
      openLots: openLots,
      sellQuantity: quantity,
      sellPriceOriginalSatang: priceOriginalSatang,
      pricePerUnitOriginal: unitSellPrice,
      sellFxRate: fxRate,
      sellFeeThbSatang: feeThbSatang,
    );

    final amountOriginalSatang = (quantity * unitSellPrice * Decimal.fromInt(100)).round().toBigInt().toInt();

    // 3-6. Record FX Rate, Transaction, Lot Updates, Investment Sales, and Audit Log atomically
    await transaction(() async {
      // 3. Record FX Rate if not THB
      if (currencyCode != 'THB' && fxRate != Decimal.one) {
        await into(fxRates).insert(
          FxRatesCompanion.insert(
            id: _uuid.v4(),
            baseCurrency: currencyCode,
            targetCurrency: 'THB',
            rate: fxRate.toString(),
            effectiveDate: tradeDate,
            note: Value('Auto-recorded from SELL $symbol trade'),
            createdAt: now,
            updatedAt: now,
          ),
          mode: InsertMode.insertOrIgnore,
        );
      }

      // 4. Record Transaction in ledger (income proceeds into destinationAccountId)
      final saleCategory = await attachedDatabase.categoriesDao.getOrCreateAssetSaleCategory();

      await into(transactions).insert(
        TransactionsCompanion.insert(
          id: txId,
          transactionType: 'income',
          categoryId: Value(saleCategory.id),
          assetId: Value(assetId),
          taxCategory: const Value('non_taxable'),
          amountOriginalSatang: amountOriginalSatang,
          currencyCode: currencyCode,
          fxRate: Value(fxRate.toString()),
          amountThbSatang: sellResult.totalSellPriceThbSatang,
          feeThbSatang: Value(feeThbSatang),
          sourceAccountId: Value(accountId),
          destinationAccountId: Value(accountId),
          transactionDate: tradeDate,
          note: Value(note ?? 'ขาย $symbol $quantity หน่วย @ $unitSellPrice $currencyCode'),
          tag: Value('investment_sell:$assetId'),
          createdAt: now,
          updatedAt: now,
        ),
      );

      // 5. Update lots and insert investment_sales
      for (final consumption in sellResult.consumptions) {
        final updatedLotState = openLots.firstWhere((l) => l.id == consumption.lotId);

        // Update lot in DB
        await (update(investmentLots)..where((l) => l.id.equals(consumption.lotId))).write(
          InvestmentLotsCompanion(
            remainingQuantity: Value(updatedLotState.remainingQuantity.toString()),
            remainingCostThbSatang: Value(updatedLotState.remainingCostThbSatang),
            status: Value(updatedLotState.status),
            updatedAt: Value(now),
          ),
        );

        // Record in investment_sales
        await into(investmentSales).insert(
          InvestmentSalesCompanion.insert(
            id: _uuid.v4(),
            sellTransactionId: txId,
            lotId: consumption.lotId,
            sellDate: tradeDate,
            quantitySold: consumption.quantitySold.toString(),
            sellPriceThbSatang: consumption.sellPriceThbSatang,
            costThbSatang: consumption.costThbSatang,
            realizedGainLossThbSatang: consumption.realizedGainLossThbSatang,
            priceGainLossThbSatang: Value(consumption.priceGainLossThbSatang),
            fxGainLossThbSatang: Value(consumption.fxGainLossThbSatang),
            sellFxRate: Value(consumption.sellFxRate.toString()),
            buyFxRate: Value(consumption.buyFxRate.toString()),
            feeThbSatang: consumption.feeThbSatang,
            createdAt: now,
            updatedAt: now,
          ),
        );
      }

      // 6. Audit Log
      await into(auditLogs).insert(
        AuditLogsCompanion.insert(
          id: _uuid.v4(),
          entityTable: 'investment_sales',
          entityId: txId,
          action: 'EXECUTE_FIFO_SELL',
          afterDataJson: Value(jsonEncode({
            'assetId': assetId,
            'sellTransactionId': txId,
            'quantitySold': quantity.toString(),
            'pricePerUnitOriginal': unitSellPrice.toString(),
            'totalRealizedGainLossThb': sellResult.totalRealizedGainLossThbSatang,
            'totalPriceGainLossThb': sellResult.totalPriceGainLossThbSatang,
            'totalFxGainLossThb': sellResult.totalFxGainLossThbSatang,
          })),
          changeTimestamp: now,
          createdAt: now,
          updatedAt: now,
        ),
      );
    });

    return sellResult;
  }

  // -------------------------------------------------------------
  // 4. FIFO RECALCULATION ON PAST TRANSACTION EDIT / DELETE
  // -------------------------------------------------------------

  Future<void> recalculateFifoForAsset(String assetId) async {
    await transaction(() async {
      final now = DateTime.now();

      final allLots = await (select(investmentLots)
            ..where((l) => l.assetId.equals(assetId) & l.deletedAt.isNull())
            ..orderBy([
              (l) => OrderingTerm.asc(l.buyDate),
              (l) => OrderingTerm.asc(l.createdAt),
              (l) => OrderingTerm.asc(l.id),
            ]))
          .get();

      final allAssetLots = await (select(investmentLots)..where((l) => l.assetId.equals(assetId))).get();
      final lotIds = allAssetLots.map((l) => l.id).toList();

      final sellTransactions = await (select(transactions)
            ..where((t) =>
                t.tag.equals('investment_sell:$assetId') &
                t.deletedAt.isNull())
            ..orderBy([
              (t) => OrderingTerm.asc(t.transactionDate),
              (t) => OrderingTerm.asc(t.createdAt),
              (t) => OrderingTerm.asc(t.id),
            ]))
          .get();
      final sellTxIds = sellTransactions.map((t) => t.id).toList();

      final List<InvestmentSale> existingActiveSales;
      if (lotIds.isEmpty && sellTxIds.isEmpty) {
        existingActiveSales = const [];
      } else {
        existingActiveSales = await (select(investmentSales)
              ..where((s) =>
                  s.deletedAt.isNull() &
                  ((lotIds.isNotEmpty ? s.lotId.isIn(lotIds) : const Constant(false)) |
                      (sellTxIds.isNotEmpty ? s.sellTransactionId.isIn(sellTxIds) : const Constant(false))))
              ..orderBy([(s) => OrderingTerm.asc(s.createdAt), (s) => OrderingTerm.asc(s.id)]))
            .get();
      }

      final existingSalesByTxId = <String, List<InvestmentSale>>{};
      for (final s in existingActiveSales) {
        existingSalesByTxId.putIfAbsent(s.sellTransactionId, () => []).add(s);
      }

      final sellAudits = await (select(auditLogs)
            ..where((a) => a.entityTable.equals('investment_sales') & a.action.equals('EXECUTE_FIFO_SELL'))
            ..orderBy([(a) => OrderingTerm.desc(a.changeTimestamp)]))
          .get();
      final auditDataBySellTxId = <String, Map<String, dynamic>>{};
      for (final log in sellAudits) {
        if (auditDataBySellTxId.containsKey(log.entityId) || log.afterDataJson == null) continue;
        try {
          final decoded = jsonDecode(log.afterDataJson!);
          if (decoded is Map<String, dynamic>) {
            auditDataBySellTxId[log.entityId] = decoded;
          }
        } catch (_) {}
      }

      // Prepare in-memory lots (pure in-memory computation before any DB mutation)
      final openLots = allLots.map((r) {
        return LotState(
          id: r.id,
          assetId: r.assetId,
          buyDate: r.buyDate,
          createdAt: r.createdAt,
          quantity: Decimal.parse(r.quantity),
          remainingQuantity: Decimal.parse(r.quantity),
          costPerUnitOriginalSatang: r.costPerUnitOriginalSatang,
          pricePerUnitOriginal: r.pricePerUnitOriginal != null ? Decimal.tryParse(r.pricePerUnitOriginal!) : null,
          fxRate: Decimal.parse(r.fxRate),
          costPerUnitThbSatang: r.costPerUnitThbSatang,
          feeThbSatang: r.feeThbSatang,
          totalCostThbSatang: r.totalCostThbSatang,
          remainingCostThbSatang: r.totalCostThbSatang,
          status: 'open',
        );
      }).toList();

      final plannedSales = <({Transaction stx, LotConsumption consumption})>[];

      // Re-play each sell transaction chronologically in memory
      for (final stx in sellTransactions) {
        Decimal? sellQty;
        final existingForTx = existingSalesByTxId[stx.id];
        if (existingForTx != null && existingForTx.isNotEmpty) {
          var sumQty = Decimal.zero;
          for (final s in existingForTx) {
            sumQty += Decimal.tryParse(s.quantitySold) ?? Decimal.zero;
          }
          if (sumQty > Decimal.zero) {
            sellQty = sumQty;
          }
        }

        final auditData = auditDataBySellTxId[stx.id];
        if (sellQty == null && auditData != null) {
          final auditQty = Decimal.tryParse('${auditData['quantitySold']}');
          if (auditQty != null && auditQty > Decimal.zero) {
            sellQty = auditQty;
          }
        }

        sellQty ??= parseSellQuantityFromNote(stx.note);

        if (sellQty == null || sellQty <= Decimal.zero) {
          debugPrint('[FIFO] Aborting recalculate for $assetId: cannot resolve quantity for sell tx ${stx.id}');
          return;
        }

        final Decimal? hintedPrice = (auditData != null
                ? Decimal.tryParse('${auditData['pricePerUnitOriginal']}')
                : null) ??
            parseUnitPriceFromNote(stx.note);

        final unitSellPrice = resolveUnitSellPriceOriginal(
          amountOriginalSatang: stx.amountOriginalSatang,
          sellQuantity: sellQty,
          hintedUnitPrice: hintedPrice,
        );
        final priceOriginalSatang =
            (unitSellPrice * Decimal.fromInt(100)).round().toBigInt().toInt();
        final fx = Decimal.tryParse(stx.fxRate) ?? Decimal.one;

        final FifoSellResult res;
        try {
          res = FifoEngine.processSell(
            openLots: openLots,
            sellQuantity: sellQty,
            sellPriceOriginalSatang: priceOriginalSatang > 0 ? priceOriginalSatang : stx.amountOriginalSatang,
            pricePerUnitOriginal: unitSellPrice,
            sellFxRate: fx,
            sellFeeThbSatang: stx.feeThbSatang,
          );
        } on InsufficientQuantityException catch (e) {
          debugPrint('[FIFO] Skipping recalculate for $assetId without wiping existing sales: $e');
          return;
        }

        for (final consumption in res.consumptions) {
          plannedSales.add((stx: stx, consumption: consumption));
        }
      }

      // Check if DB already matches the computed lots and sales (avoid unnecessary writes/timestamp churn)
      bool lotsIdentical = allLots.length == openLots.length;
      if (lotsIdentical) {
        for (int i = 0; i < allLots.length; i++) {
          final dbLot = allLots[i];
          final memLot = openLots[i];
          if (Decimal.parse(dbLot.remainingQuantity) != memLot.remainingQuantity ||
              dbLot.remainingCostThbSatang != memLot.remainingCostThbSatang ||
              dbLot.status != memLot.status) {
            lotsIdentical = false;
            break;
          }
        }
      }

      bool salesIdentical = existingActiveSales.length == plannedSales.length;
      if (salesIdentical) {
        final existingByKey = <String, InvestmentSale>{};
        for (final s in existingActiveSales) {
          final key = '${s.sellTransactionId}|${s.lotId}';
          if (existingByKey.containsKey(key)) {
            salesIdentical = false;
            break;
          }
          existingByKey[key] = s;
        }
        if (salesIdentical) {
          for (final item in plannedSales) {
            final key = '${item.stx.id}|${item.consumption.lotId}';
            final existing = existingByKey[key];
            if (existing == null ||
                Decimal.parse(existing.quantitySold) != item.consumption.quantitySold ||
                existing.sellPriceThbSatang != item.consumption.sellPriceThbSatang ||
                existing.costThbSatang != item.consumption.costThbSatang ||
                existing.realizedGainLossThbSatang != item.consumption.realizedGainLossThbSatang ||
                existing.priceGainLossThbSatang != item.consumption.priceGainLossThbSatang ||
                existing.fxGainLossThbSatang != item.consumption.fxGainLossThbSatang ||
                existing.feeThbSatang != item.consumption.feeThbSatang) {
              salesIdentical = false;
              break;
            }
          }
        }
      }

      if (lotsIdentical && salesIdentical) {
        return;
      }

      // Commit atomically: update lots, soft-delete superseded sales, insert recomputed sales
      for (int i = 0; i < allLots.length; i++) {
        final dbLot = allLots[i];
        final lotState = openLots[i];
        if (Decimal.parse(dbLot.remainingQuantity) != lotState.remainingQuantity ||
            dbLot.remainingCostThbSatang != lotState.remainingCostThbSatang ||
            dbLot.status != lotState.status) {
          await (update(investmentLots)..where((l) => l.id.equals(lotState.id))).write(
            InvestmentLotsCompanion(
              remainingQuantity: Value(lotState.remainingQuantity.toString()),
              remainingCostThbSatang: Value(lotState.remainingCostThbSatang),
              status: Value(lotState.status),
              updatedAt: Value(now),
            ),
          );
        }
      }

      if (existingActiveSales.isNotEmpty) {
        final oldIds = existingActiveSales.map((s) => s.id).toList();
        await (update(investmentSales)..where((s) => s.id.isIn(oldIds))).write(
          InvestmentSalesCompanion(
            deletedAt: Value(now),
            updatedAt: Value(now),
          ),
        );
      }

      for (final item in plannedSales) {
        final stx = item.stx;
        final consumption = item.consumption;
        await into(investmentSales).insert(
          InvestmentSalesCompanion.insert(
            id: _uuid.v4(),
            sellTransactionId: stx.id,
            lotId: consumption.lotId,
            sellDate: stx.transactionDate,
            quantitySold: consumption.quantitySold.toString(),
            sellPriceThbSatang: consumption.sellPriceThbSatang,
            costThbSatang: consumption.costThbSatang,
            realizedGainLossThbSatang: consumption.realizedGainLossThbSatang,
            priceGainLossThbSatang: Value(consumption.priceGainLossThbSatang),
            fxGainLossThbSatang: Value(consumption.fxGainLossThbSatang),
            sellFxRate: Value(consumption.sellFxRate.toString()),
            buyFxRate: Value(consumption.buyFxRate.toString()),
            feeThbSatang: consumption.feeThbSatang,
            createdAt: now,
            updatedAt: now,
          ),
        );
      }
    });
  }

  /// Updates an existing buy lot and its associated financial transaction, then re-runs FIFO calculation.
  Future<void> updateBuyLotAndTransaction({
    required String lotId,
    required DateTime buyDate,
    required Decimal quantity,
    required int priceOriginalSatang,
    Decimal? pricePerUnitOriginal,
    required Decimal fxRate,
    required int feeThbSatang,
    String? note,
  }) async {
    final now = DateTime.now();
    final lot = await (select(investmentLots)..where((l) => l.id.equals(lotId))).getSingleOrNull();
    if (lot == null) throw Exception('Lot not found: $lotId');

    final asset = await getAssetById(lot.assetId);
    final symbol = asset?.symbol ?? 'ASSET';
    final currencyCode = asset?.currencyCode ?? 'THB';

    final totalCostThbSatang = FifoEngine.calculateBuyTotalCostThbSatang(
      quantity: quantity,
      costPerUnitOriginalSatang: priceOriginalSatang,
      pricePerUnitOriginal: pricePerUnitOriginal,
      fxRate: fxRate,
      feeThbSatang: feeThbSatang,
    );

    final Decimal unitPriceOriginal = pricePerUnitOriginal ??
        (Decimal.fromInt(priceOriginalSatang) * Decimal.parse('0.01'));
    final Decimal unitPriceThb = unitPriceOriginal * fxRate;

    final costPerUnitThbSatang = (unitPriceThb * Decimal.fromInt(100)).round().toBigInt().toInt();
    final effectivePriceOriginalSatang = (unitPriceOriginal * Decimal.fromInt(100)).round().toBigInt().toInt();

    final amountOriginalSatang = (quantity * unitPriceOriginal * Decimal.fromInt(100)).round().toBigInt().toInt();
    final amountThbSatang = (Decimal.fromInt(amountOriginalSatang) * fxRate).round().toBigInt().toInt();

    // 1. Update Transactions table
    await (update(transactions)..where((t) => t.id.equals(lot.buyTransactionId))).write(
      TransactionsCompanion(
        amountOriginalSatang: Value(amountOriginalSatang),
        fxRate: Value(fxRate.toString()),
        amountThbSatang: Value(amountThbSatang),
        feeThbSatang: Value(feeThbSatang),
        transactionDate: Value(buyDate),
        note: Value(note ?? 'ซื้อ $symbol $quantity หน่วย @ $unitPriceOriginal $currencyCode'),
        updatedAt: Value(now),
      ),
    );

    // 2. Update InvestmentLots table
    await (update(investmentLots)..where((l) => l.id.equals(lotId))).write(
      InvestmentLotsCompanion(
        buyDate: Value(buyDate),
        quantity: Value(quantity.toString()),
        costPerUnitOriginalSatang: Value(effectivePriceOriginalSatang),
        fxRate: Value(fxRate.toString()),
        costPerUnitThbSatang: Value(costPerUnitThbSatang),
        pricePerUnitOriginal: Value(unitPriceOriginal.toString()),
        pricePerUnitThb: Value(unitPriceThb.toString()),
        feeThbSatang: Value(feeThbSatang),
        totalCostThbSatang: Value(totalCostThbSatang),
        updatedAt: Value(now),
      ),
    );

    // 3. Re-calculate entire FIFO history for this asset
    await recalculateFifoForAsset(lot.assetId);

    // 4. Audit Log
    await into(auditLogs).insert(
      AuditLogsCompanion.insert(
        id: const Uuid().v4(),
        entityTable: 'investment_lots',
        entityId: lotId,
        action: 'UPDATE_BUY_LOT',
        afterDataJson: Value(jsonEncode({
          'lotId': lotId,
          'assetId': lot.assetId,
          'buyDate': buyDate.toIso8601String(),
          'quantity': quantity.toString(),
          'priceOriginal': priceOriginalSatang,
          'fxRate': fxRate.toString(),
          'feeThbSatang': feeThbSatang,
          'totalCostThb': totalCostThbSatang,
        })),
        changeTimestamp: now,
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  Future<void> handleInvestmentTransactionDeleted(String transactionId, String? tag) async {
    if (tag == null) return;
    if (tag.startsWith('investment_buy:')) {
      final assetId = tag.substring('investment_buy:'.length);
      final now = DateTime.now();
      await (update(investmentLots)..where((l) => l.buyTransactionId.equals(transactionId))).write(
        InvestmentLotsCompanion(
          deletedAt: Value(now),
          updatedAt: Value(now),
        ),
      );
      await recalculateFifoForAsset(assetId);
    } else if (tag.startsWith('investment_sell:')) {
      final assetId = tag.substring('investment_sell:'.length);
      final now = DateTime.now();
      await (update(investmentSales)..where((s) => s.sellTransactionId.equals(transactionId))).write(
        InvestmentSalesCompanion(
          deletedAt: Value(now),
          updatedAt: Value(now),
        ),
      );
      await recalculateFifoForAsset(assetId);
    } else if (tag.startsWith('investment_income:')) {
      final now = DateTime.now();
      await (update(investmentIncomes)..where((i) => i.transactionId.equals(transactionId))).write(
        InvestmentIncomesCompanion(
          deletedAt: Value(now),
          updatedAt: Value(now),
        ),
      );
    }
  }

  /// Restores linked investment records when a soft-deleted investment transaction
  /// is restored from the trash bin, then recalculates FIFO for the asset.
  Future<void> handleInvestmentTransactionRestored(String transactionId, String? tag) async {
    if (tag == null) return;
    final now = DateTime.now();
    if (tag.startsWith('investment_buy:')) {
      final assetId = tag.substring('investment_buy:'.length);
      await (update(investmentLots)..where((l) => l.buyTransactionId.equals(transactionId))).write(
        InvestmentLotsCompanion(
          deletedAt: const Value(null),
          updatedAt: Value(now),
        ),
      );
      await recalculateFifoForAsset(assetId);
    } else if (tag.startsWith('investment_sell:')) {
      final assetId = tag.substring('investment_sell:'.length);
      await (update(investmentSales)..where((s) => s.sellTransactionId.equals(transactionId))).write(
        InvestmentSalesCompanion(
          deletedAt: const Value(null),
          updatedAt: Value(now),
        ),
      );
      await recalculateFifoForAsset(assetId);
    } else if (tag.startsWith('investment_income:')) {
      await (update(investmentIncomes)..where((i) => i.transactionId.equals(transactionId))).write(
        InvestmentIncomesCompanion(
          deletedAt: const Value(null),
          updatedAt: Value(now),
        ),
      );
    }
  }

  /// Repairs or reconstructs missing [InvestmentLots] when active `investment_buy:`
  /// transactions exist without a matching active lot (e.g. after partial sync or
  /// interrupted restore), using exact [Decimal] and integer satang math.
  Future<int> repairOrphanedBuyLotsFromTransactions() async {
    final now = DateTime.now();
    final affectedAssetIds = <String>{};
    int repairedCount = 0;

    final activeBuyTxs = await (select(transactions)
          ..where((t) => t.deletedAt.isNull() & t.tag.like('investment_buy:%')))
        .get();
    if (activeBuyTxs.isEmpty) return 0;

    final activeBuyTxMap = {for (final tx in activeBuyTxs) tx.id: tx};
    final allLots = await select(investmentLots).get();
    final lotsByBuyTxId = {for (final l in allLots) l.buyTransactionId: l};
    final existingLotIds = {for (final l in allLots) l.id};

    // Case A: Soft-deleted lot whose buy transaction is still active
    for (final lot in allLots) {
      if (lot.deletedAt != null && activeBuyTxMap.containsKey(lot.buyTransactionId)) {
        await (update(investmentLots)..where((l) => l.id.equals(lot.id))).write(
          InvestmentLotsCompanion(
            deletedAt: const Value(null),
            updatedAt: Value(now),
          ),
        );
        affectedAssetIds.add(lot.assetId);
        repairedCount++;
      }
    }

    // Load ALL assets (active and soft-deleted) plus active accounts & currencies once
    final allAssets = await select(assets).get();
    final allAssetMap = {for (final a in allAssets) a.id: a};
    final activeAssetMap = {for (final a in allAssets) if (a.deletedAt == null) a.id: a};

    final activeAccounts = await (select(accounts)..where((a) => a.deletedAt.isNull())).get();
    final activeAccountIds = {for (final a in activeAccounts) a.id};
    final existingCurrencies = (await select(currencies).get()).map((c) => c.code).toSet();

    Future<bool> ensureAssetActiveForTx(Transaction tx, String assetId) async {
      if (activeAssetMap.containsKey(assetId)) return true;

      final existing = allAssetMap[assetId];
      if (existing != null) {
        await (update(assets)..where((a) => a.id.equals(assetId))).write(
          AssetsCompanion(
            deletedAt: const Value(null),
            updatedAt: Value(now),
          ),
        );
        final restored = existing.copyWith(deletedAt: const Value(null), updatedAt: now);
        allAssetMap[assetId] = restored;
        activeAssetMap[assetId] = restored;
        affectedAssetIds.add(assetId);
        repairedCount++;
        return true;
      }

      // Completely missing asset row: reconstruct from the active buy transaction note
      if (activeAccounts.isEmpty) return false;

      final parsed = parseBuyNote(tx.note);
      final symbol = parsed?.symbol ?? 'ASSET';
      final rawCurrency = (parsed?.currency ?? tx.currencyCode).trim().toUpperCase();
      final currencyCode = existingCurrencies.contains(rawCurrency)
          ? rawCurrency
          : (existingCurrencies.contains('THB') ? 'THB' : existingCurrencies.firstOrNull ?? 'THB');
      final defaultAccountId =
          (tx.sourceAccountId != null && activeAccountIds.contains(tx.sourceAccountId))
              ? tx.sourceAccountId!
              : activeAccounts.first.id;
      final assetType = inferRecoveredAssetType(symbol: symbol, currencyCode: currencyCode);
      final extraJson = assetType == 'mutual_fund'
          ? AssetPriceSyncConfig.mergeIntoExtraDetailsJson(
              '{"source":"custom"}',
              AssetPriceSyncConfig(mode: PriceSyncMode.thaiMutualFund, customSymbol: symbol),
            )
          : '{"source":"custom"}';

      await into(assets).insert(
        AssetsCompanion.insert(
          id: assetId,
          symbol: symbol,
          name: symbol,
          assetType: assetType,
          currencyCode: currencyCode,
          defaultAccountId: defaultAccountId,
          icon: Value('ticker:${symbol.toUpperCase()}'),
          extraDetailsJson: Value(extraJson),
          createdAt: tx.createdAt,
          updatedAt: now,
        ),
        mode: InsertMode.insertOrIgnore,
      );

      final inserted = await (select(assets)..where((a) => a.id.equals(assetId))).getSingleOrNull();
      if (inserted == null) return false;

      await into(auditLogs).insert(
        AuditLogsCompanion.insert(
          id: _uuid.v4(),
          entityTable: 'assets',
          entityId: assetId,
          action: 'REPAIR_MISSING_ASSET',
          afterDataJson: Value(jsonEncode({
            'assetId': assetId,
            'symbol': symbol,
            'assetType': assetType,
            'currencyCode': currencyCode,
            'fromBuyTxId': tx.id,
          })),
          changeTimestamp: now,
          createdAt: now,
          updatedAt: now,
        ),
      );

      allAssetMap[assetId] = inserted;
      activeAssetMap[assetId] = inserted;
      affectedAssetIds.add(assetId);
      repairedCount++;
      return true;
    }

    // Ensure parent assets are active for Case A restored lots too
    for (final lot in allLots) {
      if (activeBuyTxMap.containsKey(lot.buyTransactionId)) {
        final parentTx = activeBuyTxMap[lot.buyTransactionId]!;
        await ensureAssetActiveForTx(parentTx, lot.assetId);
      }
    }

    final createBuyAudits = await (select(auditLogs)
          ..where((a) => a.entityTable.equals('investment_lots') & a.action.equals('CREATE_BUY_LOT')))
        .get();
    final parsedBuyAudits = <({
      DateTime changeTimestamp,
      String assetId,
      String? lotId,
      int? totalCostThb,
      String? quantity,
      int? priceOriginal,
      String? fxRate,
    })>[];
    for (final log in createBuyAudits) {
      if (log.afterDataJson == null) continue;
      try {
        final data = jsonDecode(log.afterDataJson!) as Map<String, dynamic>;
        final aid = data['assetId'] as String?;
        if (aid == null || aid.isEmpty) continue;
        parsedBuyAudits.add((
          changeTimestamp: log.changeTimestamp,
          assetId: aid,
          lotId: data['lotId'] as String?,
          totalCostThb: (data['totalCostThb'] as num?)?.toInt(),
          quantity: data['quantity']?.toString(),
          priceOriginal: (data['priceOriginal'] as num?)?.toInt(),
          fxRate: data['fxRate']?.toString(),
        ));
      } catch (_) {}
    }

    // Case B: Active investment_buy:<assetId> transaction with missing asset or missing investment_lots row
    for (final tx in activeBuyTxs) {
      final tagAssetId = tx.tag!.substring('investment_buy:'.length).trim();
      final assetId = tagAssetId.isNotEmpty ? tagAssetId : (tx.assetId ?? '');
      if (assetId.isEmpty) continue;

      final assetReady = await ensureAssetActiveForTx(tx, assetId);
      if (!assetReady) continue;

      if (tx.assetId != assetId) {
        await (update(transactions)..where((t) => t.id.equals(tx.id))).write(
          TransactionsCompanion(
            assetId: Value(assetId),
            updatedAt: Value(now),
          ),
        );
      }

      if (lotsByBuyTxId.containsKey(tx.id)) continue;

      Decimal? recoveredQty;
      Decimal? recoveredUnitPriceOriginal;
      Decimal recoveredFx = Decimal.tryParse(tx.fxRate) ?? Decimal.one;
      final int recoveredFeeSatang = tx.feeThbSatang;
      String? auditLotId;

      // 1. Check CREATE_BUY_LOT audit logs for exact quantity/price/fx (pre-parsed once)
      final expectedTotalCost = tx.amountThbSatang + tx.feeThbSatang;
      int bestTimeDiffMs = 5 * 60 * 1000;
      for (final audit in parsedBuyAudits) {
        if (audit.assetId != assetId) continue;
        final candidateLotId = audit.lotId;
        if (candidateLotId != null && existingLotIds.contains(candidateLotId)) continue;

        final totalCostMatch = audit.totalCostThb == expectedTotalCost;
        final diffMs = tx.createdAt.difference(audit.changeTimestamp).inMilliseconds.abs();
        if (totalCostMatch && diffMs <= bestTimeDiffMs) {
          bestTimeDiffMs = diffMs;
          recoveredQty = audit.quantity != null ? Decimal.tryParse(audit.quantity!) : null;
          final priceOrigSatang = audit.priceOriginal;
          if (priceOrigSatang != null && priceOrigSatang > 0) {
            recoveredUnitPriceOriginal = Decimal.fromInt(priceOrigSatang) * Decimal.parse('0.01');
          }
          recoveredFx = Decimal.tryParse(audit.fxRate ?? tx.fxRate) ?? recoveredFx;
          auditLotId = candidateLotId;
        }
      }

      // 2. Fallback: parse standard buy note ("ซื้อ SYM QTY หน่วย @ PRICE CUR"), including multi-word symbols
      if (recoveredQty == null && tx.note != null) {
        final parsed = parseBuyNote(tx.note);
        if (parsed != null) {
          recoveredQty = parsed.qty;
          recoveredUnitPriceOriginal = parsed.unitPrice;
        }
      }

      if (recoveredQty == null || recoveredQty <= Decimal.zero) continue;

      if (recoveredUnitPriceOriginal == null || recoveredUnitPriceOriginal <= Decimal.zero) {
        if (tx.amountOriginalSatang > 0) {
          final totalOrig = Decimal.fromInt(tx.amountOriginalSatang) * Decimal.parse('0.01');
          recoveredUnitPriceOriginal = (totalOrig / recoveredQty).toDecimal(scaleOnInfinitePrecision: 8);
        }
      }

      if (recoveredUnitPriceOriginal == null || recoveredUnitPriceOriginal <= Decimal.zero) continue;

      final effectivePriceOriginalSatang =
          (recoveredUnitPriceOriginal * Decimal.fromInt(100)).round().toBigInt().toInt();
      final unitPriceThb = recoveredUnitPriceOriginal * recoveredFx;
      final costPerUnitThbSatang = (unitPriceThb * Decimal.fromInt(100)).round().toBigInt().toInt();
      final totalCostThbSatang = FifoEngine.calculateBuyTotalCostThbSatang(
        quantity: recoveredQty,
        costPerUnitOriginalSatang: effectivePriceOriginalSatang,
        pricePerUnitOriginal: recoveredUnitPriceOriginal,
        fxRate: recoveredFx,
        feeThbSatang: recoveredFeeSatang,
      );

      final newLotId = (auditLotId != null && !existingLotIds.contains(auditLotId)) ? auditLotId : _uuid.v4();
      existingLotIds.add(newLotId);

      await into(investmentLots).insert(
        InvestmentLotsCompanion.insert(
          id: newLotId,
          assetId: assetId,
          buyTransactionId: tx.id,
          buyDate: tx.transactionDate,
          quantity: recoveredQty.toString(),
          remainingQuantity: recoveredQty.toString(),
          costPerUnitOriginalSatang: effectivePriceOriginalSatang,
          fxRate: recoveredFx.toString(),
          costPerUnitThbSatang: costPerUnitThbSatang,
          pricePerUnitOriginal: Value(recoveredUnitPriceOriginal.toString()),
          pricePerUnitThb: Value(unitPriceThb.toString()),
          feeThbSatang: recoveredFeeSatang,
          totalCostThbSatang: Value(totalCostThbSatang),
          remainingCostThbSatang: Value(totalCostThbSatang),
          status: 'open',
          createdAt: tx.createdAt,
          updatedAt: now,
        ),
      );

      await into(auditLogs).insert(
        AuditLogsCompanion.insert(
          id: _uuid.v4(),
          entityTable: 'investment_lots',
          entityId: newLotId,
          action: 'REPAIR_BUY_LOT',
          afterDataJson: Value(jsonEncode({
            'lotId': newLotId,
            'assetId': assetId,
            'buyTransactionId': tx.id,
            'quantity': recoveredQty.toString(),
            'totalCostThb': totalCostThbSatang,
          })),
          changeTimestamp: now,
          createdAt: now,
          updatedAt: now,
        ),
      );

      affectedAssetIds.add(assetId);
      repairedCount++;
    }

    for (final assetId in affectedAssetIds) {
      await recalculateFifoForAsset(assetId);
    }

    return repairedCount;
  }

  /// Repairs or reconstructs missing [InvestmentSales] when active `investment_sell:`
  /// transactions exist without active [InvestmentSales] rows (e.g. after partial sync
  /// or an interrupted FIFO recalculation).
  Future<int> repairOrphanedSellSalesFromTransactions() async {
    final now = DateTime.now();
    final activeSellTxs = await (select(transactions)
          ..where((t) => t.deletedAt.isNull() & t.tag.like('investment_sell:%')))
        .get();
    if (activeSellTxs.isEmpty) return 0;

    final allSales = await select(investmentSales).get();
    final activeSalesByTxId = <String, List<InvestmentSale>>{};
    final deletedSalesByTxId = <String, List<InvestmentSale>>{};
    for (final s in allSales) {
      if (s.deletedAt == null) {
        activeSalesByTxId.putIfAbsent(s.sellTransactionId, () => []).add(s);
      } else {
        deletedSalesByTxId.putIfAbsent(s.sellTransactionId, () => []).add(s);
      }
    }

    final activeLots = await (select(investmentLots)..where((l) => l.deletedAt.isNull())).get();
    final activeLotIds = {for (final l in activeLots) l.id};

    final restoredAssetIds = <String>{};
    final reconstructAssetIds = <String>{};
    final orphanedSellTxIdsByAsset = <String, Set<String>>{};
    int repairedCount = 0;

    for (final stx in activeSellTxs) {
      if (activeSalesByTxId.containsKey(stx.id)) continue;

      final tagAssetId = stx.tag!.substring('investment_sell:'.length).trim();
      final assetId = tagAssetId.isNotEmpty ? tagAssetId : (stx.assetId ?? '');
      if (assetId.isEmpty) continue;

      final deletedRows = deletedSalesByTxId[stx.id];
      if (deletedRows != null &&
          deletedRows.isNotEmpty &&
          deletedRows.every((s) => activeLotIds.contains(s.lotId))) {
        final idsToRestore = deletedRows.map((s) => s.id).toList();
        await (update(investmentSales)..where((s) => s.id.isIn(idsToRestore))).write(
          InvestmentSalesCompanion(
            deletedAt: const Value(null),
            updatedAt: Value(now),
          ),
        );
        restoredAssetIds.add(assetId);
        repairedCount++;
      } else {
        reconstructAssetIds.add(assetId);
        orphanedSellTxIdsByAsset.putIfAbsent(assetId, () => <String>{}).add(stx.id);
      }
    }

    if (restoredAssetIds.isNotEmpty) {
      await reconcileLotsWithActiveSales(assetIds: restoredAssetIds);
    }

    for (final assetId in reconstructAssetIds) {
      await recalculateFifoForAsset(assetId);
      final targetTxIds = orphanedSellTxIdsByAsset[assetId] ?? const <String>{};
      if (targetTxIds.isNotEmpty) {
        final nowActiveSales = await (select(investmentSales)
              ..where((s) => s.deletedAt.isNull() & s.sellTransactionId.isIn(targetTxIds.toList())))
            .get();
        final recoveredTxIds = nowActiveSales.map((s) => s.sellTransactionId).toSet();
        repairedCount += recoveredTxIds.length;
      }
    }

    return repairedCount;
  }

  /// Soft-deletes duplicate active [InvestmentLots] sharing the same `buyTransactionId`,
  /// preferring lots referenced by active [InvestmentSales] and then the earliest created lot.
  Future<List<String>> deduplicateInvestmentLots() async {
    final activeLots = await (select(investmentLots)
          ..where((l) => l.deletedAt.isNull())
          ..orderBy([(l) => OrderingTerm.asc(l.createdAt), (l) => OrderingTerm.asc(l.id)]))
        .get();
    if (activeLots.length <= 1) return const [];

    final byBuyTx = <String, List<InvestmentLot>>{};
    for (final lot in activeLots) {
      byBuyTx.putIfAbsent(lot.buyTransactionId, () => []).add(lot);
    }

    final duplicateGroups = byBuyTx.values.where((g) => g.length > 1).toList();
    if (duplicateGroups.isEmpty) return const [];

    final activeSales = await (select(investmentSales)..where((s) => s.deletedAt.isNull())).get();
    final referencedLotIds = {for (final s in activeSales) s.lotId};

    final now = DateTime.now();
    final removedIds = <String>[];
    for (final group in duplicateGroups) {
      group.sort((a, b) {
        final aRef = referencedLotIds.contains(a.id) ? 0 : 1;
        final bRef = referencedLotIds.contains(b.id) ? 0 : 1;
        if (aRef != bRef) return aRef.compareTo(bRef);
        final createdCmp = a.createdAt.compareTo(b.createdAt);
        if (createdCmp != 0) return createdCmp;
        return a.id.compareTo(b.id);
      });
      for (int i = 1; i < group.length; i++) {
        removedIds.add(group[i].id);
      }
    }

    if (removedIds.isNotEmpty) {
      await (update(investmentLots)..where((l) => l.id.isIn(removedIds))).write(
        InvestmentLotsCompanion(
          deletedAt: Value(now),
          updatedAt: Value(now),
        ),
      );
    }
    return removedIds;
  }

  /// Soft-deletes duplicate active [InvestmentSales] for the same `(sellTransactionId, lotId)`,
  /// keeping the earliest created record (e.g. original iPad record over later reconstructions).
  Future<List<String>> deduplicateInvestmentSales() async {
    final activeSales = await (select(investmentSales)
          ..where((s) => s.deletedAt.isNull())
          ..orderBy([(s) => OrderingTerm.asc(s.createdAt), (s) => OrderingTerm.asc(s.id)]))
        .get();
    if (activeSales.length <= 1) return const [];

    final byKey = <String, List<InvestmentSale>>{};
    for (final sale in activeSales) {
      byKey.putIfAbsent('${sale.sellTransactionId}|${sale.lotId}', () => []).add(sale);
    }

    final duplicateGroups = byKey.values.where((g) => g.length > 1).toList();
    if (duplicateGroups.isEmpty) return const [];

    final now = DateTime.now();
    final removedIds = <String>[];
    for (final group in duplicateGroups) {
      group.sort((a, b) {
        final createdCmp = a.createdAt.compareTo(b.createdAt);
        if (createdCmp != 0) return createdCmp;
        return a.id.compareTo(b.id);
      });
      for (int i = 1; i < group.length; i++) {
        removedIds.add(group[i].id);
      }
    }

    if (removedIds.isNotEmpty) {
      await (update(investmentSales)..where((s) => s.id.isIn(removedIds))).write(
        InvestmentSalesCompanion(
          deletedAt: Value(now),
          updatedAt: Value(now),
        ),
      );
    }
    return removedIds;
  }

  /// Ensures active [InvestmentLots] that already have active [InvestmentSales] accurately
  /// reflect `remainingQuantity`, `remainingCostThbSatang`, and `status` (`closed`/`partially_closed`).
  /// Never re-opens lots that have zero active sales (preserving safety when sales are missing).
  Future<int> reconcileLotsWithActiveSales({Set<String>? assetIds}) async {
    final lotQuery = select(investmentLots)..where((l) => l.deletedAt.isNull());
    if (assetIds != null && assetIds.isNotEmpty) {
      lotQuery.where((l) => l.assetId.isIn(assetIds.toList()));
    }
    final activeLots = await lotQuery.get();
    if (activeLots.isEmpty) return 0;

    final lotIds = activeLots.map((l) => l.id).toList();
    final activeSales = await (select(investmentSales)
          ..where((s) => s.deletedAt.isNull() & s.lotId.isIn(lotIds)))
        .get();
    if (activeSales.isEmpty) return 0;

    final salesByLotId = <String, List<InvestmentSale>>{};
    for (final sale in activeSales) {
      salesByLotId.putIfAbsent(sale.lotId, () => []).add(sale);
    }

    final now = DateTime.now();
    int correctedCount = 0;

    for (final lot in activeLots) {
      final sales = salesByLotId[lot.id];
      if (sales == null || sales.isEmpty) continue;

      final lotQty = Decimal.parse(lot.quantity);
      var soldQty = Decimal.zero;
      int soldCost = 0;
      for (final s in sales) {
        soldQty += Decimal.parse(s.quantitySold);
        soldCost += s.costThbSatang;
      }

      final remQty = lotQty - soldQty;
      final Decimal expectedRemQty;
      final int expectedRemCost;
      final String expectedStatus;

      if (remQty <= Decimal.zero) {
        expectedRemQty = Decimal.zero;
        expectedRemCost = 0;
        expectedStatus = 'closed';
      } else {
        expectedRemQty = remQty;
        expectedRemCost = (lot.totalCostThbSatang - soldCost).clamp(0, lot.totalCostThbSatang);
        expectedStatus = 'partially_closed';
      }

      if (Decimal.parse(lot.remainingQuantity) != expectedRemQty ||
          lot.remainingCostThbSatang != expectedRemCost ||
          lot.status != expectedStatus) {
        await (update(investmentLots)..where((l) => l.id.equals(lot.id))).write(
          InvestmentLotsCompanion(
            remainingQuantity: Value(expectedRemQty.toString()),
            remainingCostThbSatang: Value(expectedRemCost),
            status: Value(expectedStatus),
            updatedAt: Value(now),
          ),
        );
        correctedCount++;
      }
    }

    return correctedCount;
  }

  // -------------------------------------------------------------
  // 5. INVESTMENT INCOMES (DIVIDENDS / INTEREST)
  // -------------------------------------------------------------

  Future<String> recordInvestmentIncome({
    required String assetId,
    required String accountId,
    required String incomeType, // dividend, interest, bond_coupon, other
    required DateTime incomeDate,
    required int grossAmountOriginalSatang,
    required String currencyCode,
    required Decimal fxRate,
    required int withholdingTaxThbSatang,
    required int dividendTaxCreditSatang,
    required int netAmountThbSatang,
    required bool isForeignIncome,
    String? note,
  }) async {
    final now = DateTime.now();
    final txId = _uuid.v4();
    final incomeId = _uuid.v4();

    final asset = await getAssetById(assetId);
    final symbol = asset?.symbol ?? 'ASSET';

    final grossThbSatang = (Decimal.fromInt(grossAmountOriginalSatang) * fxRate).round().toBigInt().toInt();

    // 1. Record FX rate if foreign
    if (currencyCode != 'THB' && fxRate != Decimal.one) {
      await into(fxRates).insert(
        FxRatesCompanion.insert(
          id: _uuid.v4(),
          baseCurrency: currencyCode,
          targetCurrency: 'THB',
          rate: fxRate.toString(),
          effectiveDate: incomeDate,
          note: Value('Auto-recorded from $incomeType $symbol'),
          createdAt: now,
          updatedAt: now,
        ),
        mode: InsertMode.insertOrIgnore,
      );
    }

    // 2. Ledger Transaction
    final catList = await (db.select(db.categories)
          ..where((c) =>
              c.deletedAt.isNull() &
              (c.id.equals('cat-inc-0000-4000-8000-000000000003') |
               c.nameTh.equals('ดอกเบี้ยและเงินปันผล'))))
        .get();
    final dividendCatId = catList.isNotEmpty ? catList.first.id : 'cat-inc-0000-4000-8000-000000000003';

    await into(transactions).insert(
      TransactionsCompanion.insert(
        id: txId,
        transactionType: 'income',
        categoryId: Value(dividendCatId),
        taxCategory: Value(isForeignIncome ? '40_4_dividend_foreign' : '40_4_dividend_th'),
        amountOriginalSatang: grossAmountOriginalSatang,
        currencyCode: currencyCode,
        fxRate: Value(fxRate.toString()),
        amountThbSatang: grossThbSatang,
        feeThbSatang: const Value(0),
        withholdingTaxSatang: Value(withholdingTaxThbSatang),
        sourceAccountId: Value(accountId),
        destinationAccountId: Value(accountId),
        assetId: Value(assetId),
        transactionDate: incomeDate,
        note: Value(note ?? 'เงินปันผล/ดอกเบี้ย $symbol'),
        tag: Value('investment_income:$assetId'),
        createdAt: now,
        updatedAt: now,
      ),
    );

    // 3. Record InvestmentIncome
    await into(investmentIncomes).insert(
      InvestmentIncomesCompanion.insert(
        id: incomeId,
        transactionId: txId,
        assetId: assetId,
        incomeType: incomeType,
        grossAmountOriginalSatang: grossAmountOriginalSatang,
        currencyCode: currencyCode,
        fxRate: fxRate.toString(),
        grossAmountThbSatang: grossThbSatang,
        withholdingTaxThbSatang: Value(withholdingTaxThbSatang),
        dividendTaxCreditSatang: Value(isForeignIncome ? 0 : dividendTaxCreditSatang),
        netAmountThbSatang: netAmountThbSatang,
        isForeignIncome: Value(isForeignIncome),
        note: Value(note),
        createdAt: now,
        updatedAt: now,
      ),
    );

    return incomeId;
  }

  Future<List<InvestmentIncomeRecord>> getInvestmentIncomes({
    String? assetId,
    int? year,
  }) async {
    final query = select(investmentIncomes)
      ..where((i) {
        final base = i.deletedAt.isNull();
        return assetId != null ? base & i.assetId.equals(assetId) : base;
      });
    final incomeRows = await query.get();
    if (incomeRows.isEmpty) return [];

    final txIds = incomeRows.map((i) => i.transactionId).toSet().toList();
    final txRows = await (select(transactions)..where((t) => t.id.isIn(txIds))).get();
    final txMap = {for (final t in txRows) t.id: t};

    final allAssets = await (select(assets)).get();
    final assetMap = {for (final a in allAssets) a.id: a};

    final allAccounts = await (select(accounts)).get();
    final accountMap = {for (final acc in allAccounts) acc.id: acc};

    final records = <InvestmentIncomeRecord>[];
    for (final inc in incomeRows) {
      final tx = txMap[inc.transactionId];
      // Exclude orphan incomes whose linked ledger transaction was soft-deleted.
      if (tx != null && tx.deletedAt != null) continue;

      final incomeDate = tx?.transactionDate ?? inc.createdAt;
      if (year != null && incomeDate.toLocal().year != year) continue;

      final accountId = tx?.destinationAccountId ?? tx?.sourceAccountId;
      final acc = accountId != null ? accountMap[accountId] : null;
      final fx = Decimal.tryParse(inc.fxRate) ?? Decimal.one;

      records.add(InvestmentIncomeRecord(
        id: inc.id,
        transactionId: inc.transactionId,
        assetId: inc.assetId,
        asset: assetMap[inc.assetId],
        accountId: accountId,
        accountName: acc?.name,
        incomeType: inc.incomeType,
        incomeDate: incomeDate,
        grossAmountOriginalSatang: inc.grossAmountOriginalSatang,
        currencyCode: inc.currencyCode,
        fxRate: fx,
        grossAmountThbSatang: inc.grossAmountThbSatang,
        withholdingTaxThbSatang: inc.withholdingTaxThbSatang,
        dividendTaxCreditSatang: inc.dividendTaxCreditSatang,
        netAmountThbSatang: inc.netAmountThbSatang,
        isForeignIncome: inc.isForeignIncome,
        note: inc.note ?? tx?.note,
      ));
    }

    records.sort((a, b) {
      final cmp = b.incomeDate.compareTo(a.incomeDate);
      if (cmp != 0) return cmp;
      return b.id.compareTo(a.id);
    });
    return records;
  }

  Future<InvestmentIncomeRecord?> getInvestmentIncomeByTransactionId(String transactionId) async {
    final inc = await (select(investmentIncomes)
          ..where((i) => i.transactionId.equals(transactionId) & i.deletedAt.isNull()))
        .getSingleOrNull();
    if (inc == null) return null;

    final tx = await (select(transactions)..where((t) => t.id.equals(transactionId))).getSingleOrNull();
    if (tx != null && tx.deletedAt != null) return null;

    final asset = await getAssetById(inc.assetId);
    final accountId = tx?.destinationAccountId ?? tx?.sourceAccountId;
    final acc = accountId != null
        ? await (select(accounts)..where((a) => a.id.equals(accountId))).getSingleOrNull()
        : null;

    return InvestmentIncomeRecord(
      id: inc.id,
      transactionId: inc.transactionId,
      assetId: inc.assetId,
      asset: asset,
      accountId: accountId,
      accountName: acc?.name,
      incomeType: inc.incomeType,
      incomeDate: tx?.transactionDate ?? inc.createdAt,
      grossAmountOriginalSatang: inc.grossAmountOriginalSatang,
      currencyCode: inc.currencyCode,
      fxRate: Decimal.tryParse(inc.fxRate) ?? Decimal.one,
      grossAmountThbSatang: inc.grossAmountThbSatang,
      withholdingTaxThbSatang: inc.withholdingTaxThbSatang,
      dividendTaxCreditSatang: inc.dividendTaxCreditSatang,
      netAmountThbSatang: inc.netAmountThbSatang,
      isForeignIncome: inc.isForeignIncome,
      note: inc.note ?? tx?.note,
    );
  }

  Future<bool> updateInvestmentIncome({
    required String incomeId,
    required String assetId,
    required String accountId,
    required String incomeType,
    required DateTime incomeDate,
    required int grossAmountOriginalSatang,
    required String currencyCode,
    required Decimal fxRate,
    required int withholdingTaxThbSatang,
    required int dividendTaxCreditSatang,
    required int netAmountThbSatang,
    required bool isForeignIncome,
    String? note,
  }) async {
    final now = DateTime.now();
    final updated = await transaction(() async {
      final existing = await (select(investmentIncomes)
            ..where((i) => i.id.equals(incomeId) & i.deletedAt.isNull()))
          .getSingleOrNull();
      if (existing == null) return false;

      final existingTx = await (select(transactions)
            ..where((t) => t.id.equals(existing.transactionId)))
          .getSingleOrNull();

      final asset = await getAssetById(assetId);
      final symbol = asset?.symbol ?? 'ASSET';
      final grossThbSatang =
          (Decimal.fromInt(grossAmountOriginalSatang) * fxRate).round().toBigInt().toInt();
      final effectiveTaxCredit = isForeignIncome ? 0 : dividendTaxCreditSatang;
      final trimmedNote = note?.trim();
      final effectiveNote = (trimmedNote != null && trimmedNote.isNotEmpty)
          ? trimmedNote
          : 'เงินปันผล/ดอกเบี้ย $symbol';

      if (currencyCode != 'THB' && fxRate != Decimal.one) {
        await into(fxRates).insert(
          FxRatesCompanion.insert(
            id: _uuid.v4(),
            baseCurrency: currencyCode,
            targetCurrency: 'THB',
            rate: fxRate.toString(),
            effectiveDate: incomeDate,
            note: Value('Auto-recorded from updated $incomeType $symbol'),
            createdAt: now,
            updatedAt: now,
          ),
          mode: InsertMode.insertOrIgnore,
        );
      }

      await (update(investmentIncomes)..where((i) => i.id.equals(incomeId))).write(
        InvestmentIncomesCompanion(
          assetId: Value(assetId),
          incomeType: Value(incomeType),
          grossAmountOriginalSatang: Value(grossAmountOriginalSatang),
          currencyCode: Value(currencyCode),
          fxRate: Value(fxRate.toString()),
          grossAmountThbSatang: Value(grossThbSatang),
          withholdingTaxThbSatang: Value(withholdingTaxThbSatang),
          dividendTaxCreditSatang: Value(effectiveTaxCredit),
          netAmountThbSatang: Value(netAmountThbSatang),
          isForeignIncome: Value(isForeignIncome),
          note: Value((trimmedNote != null && trimmedNote.isNotEmpty) ? trimmedNote : null),
          updatedAt: Value(now),
        ),
      );

      final taxCategory =
          isForeignIncome ? '40_4_dividend_foreign' : '40_4_dividend_th';
      final newTag = 'investment_income:$assetId';

      if (existingTx != null) {
        await (update(transactions)..where((t) => t.id.equals(existingTx.id))).write(
          TransactionsCompanion(
            taxCategory: Value(taxCategory),
            amountOriginalSatang: Value(grossAmountOriginalSatang),
            currencyCode: Value(currencyCode),
            fxRate: Value(fxRate.toString()),
            amountThbSatang: Value(grossThbSatang),
            feeThbSatang: const Value(0),
            withholdingTaxSatang: Value(withholdingTaxThbSatang),
            sourceAccountId: Value(accountId),
            destinationAccountId: Value(accountId),
            assetId: Value(assetId),
            transactionDate: Value(incomeDate),
            note: Value(effectiveNote),
            tag: Value(newTag),
            updatedAt: Value(now),
          ),
        );

        await into(auditLogs).insert(
          AuditLogsCompanion.insert(
            id: _uuid.v4(),
            entityTable: 'transactions',
            entityId: existingTx.id,
            action: 'UPDATE',
            beforeDataJson: Value(jsonEncode({
              'asset_id': existingTx.assetId,
              'source_account_id': existingTx.sourceAccountId,
              'amount_original_satang': existingTx.amountOriginalSatang,
              'amount_thb_satang': existingTx.amountThbSatang,
              'withholding_tax_satang': existingTx.withholdingTaxSatang,
              'transaction_date': existingTx.transactionDate.toIso8601String(),
              'note': existingTx.note,
            })),
            afterDataJson: Value(jsonEncode({
              'asset_id': assetId,
              'source_account_id': accountId,
              'amount_original_satang': grossAmountOriginalSatang,
              'amount_thb_satang': netAmountThbSatang,
              'withholding_tax_satang': withholdingTaxThbSatang,
              'transaction_date': incomeDate.toIso8601String(),
              'note': effectiveNote,
            })),
            changeTimestamp: now,
            createdAt: now,
            updatedAt: now,
          ),
        );
      }

      return true;
    });

    if (updated) {
      attachedDatabase.transactionsDao.onLedgerModified?.call();
    }
    return updated;
  }

  Future<bool> softDeleteInvestmentIncome(String incomeId) async {
    final existing = await (select(investmentIncomes)
          ..where((i) => i.id.equals(incomeId) & i.deletedAt.isNull()))
        .getSingleOrNull();
    if (existing == null) return false;

    final txDeleted = await attachedDatabase.transactionsDao
        .softDeleteTransaction(existing.transactionId);
    if (!txDeleted) {
      final now = DateTime.now();
      await (update(investmentIncomes)..where((i) => i.id.equals(incomeId))).write(
        InvestmentIncomesCompanion(
          deletedAt: Value(now),
          updatedAt: Value(now),
        ),
      );
      attachedDatabase.transactionsDao.onLedgerModified?.call();
    }
    return true;
  }

  // -------------------------------------------------------------
  // 6. MONTHLY VALUATION & ASSET PRICES
  // -------------------------------------------------------------

  Future<void> deduplicateAssetPrices() async {
    final allPrices = await (select(assetPrices)
          ..where((p) => p.deletedAt.isNull())
          ..orderBy([
            (p) => OrderingTerm.asc(p.assetId),
            (p) => OrderingTerm.desc(p.updatedAt),
            (p) => OrderingTerm.desc(p.createdAt),
            (p) => OrderingTerm.desc(p.priceDate),
          ]))
        .get();

    final seen = <String>{};
    for (final price in allPrices) {
      final key = '${price.assetId}_${price.priceDate.year}_${price.priceDate.month}_${price.priceDate.day}';
      if (seen.contains(key)) {
        await (update(assetPrices)..where((p) => p.id.equals(price.id))).write(
          AssetPricesCompanion(
            deletedAt: Value(DateTime.now()),
            updatedAt: Value(DateTime.now()),
          ),
        );
      } else {
        seen.add(key);
      }
    }
  }

  Future<void> recordAssetPrice({
    required String assetId,
    required DateTime priceDate,
    required int marketPriceOriginalSatang,
    Decimal? marketPriceOriginal,
    required Decimal fxRate,
    bool supersedeFutureDates = false,
    bool syncFxRate = true,
  }) async {
    final now = DateTime.now();
    final dayStart = DateTime(priceDate.year, priceDate.month, priceDate.day);
    final dayEnd = dayStart.add(const Duration(days: 1));
    final Decimal unitMarketPrice = marketPriceOriginal ??
        (Decimal.fromInt(marketPriceOriginalSatang) * Decimal.parse('0.01'));
    final Decimal unitMarketPriceThb = unitMarketPrice * fxRate;
    final priceThbSatang = (unitMarketPriceThb * Decimal.fromInt(100)).round().toBigInt().toInt();
    final effectivePriceOriginalSatang = (unitMarketPrice * Decimal.fromInt(100)).round().toBigInt().toInt();

    // Check if price records for this asset on this calendar day already exist
    final existingList = await (select(assetPrices)
          ..where((p) =>
              p.assetId.equals(assetId) &
              p.priceDate.isBiggerOrEqualValue(dayStart) &
              p.priceDate.isSmallerThanValue(dayEnd) &
              p.deletedAt.isNull())
          ..orderBy([
            (p) => OrderingTerm.desc(p.updatedAt),
            (p) => OrderingTerm.desc(p.createdAt),
          ]))
        .get();

    if (existingList.isNotEmpty) {
      final primary = existingList.first;
      await (update(assetPrices)..where((p) => p.id.equals(primary.id))).write(
        AssetPricesCompanion(
          priceDate: Value(dayStart),
          marketPriceOriginalSatang: Value(effectivePriceOriginalSatang),
          fxRate: Value(fxRate.toString()),
          marketPriceThbSatang: Value(priceThbSatang),
          marketPriceOriginal: Value(unitMarketPrice.toString()),
          marketPriceThb: Value(unitMarketPriceThb.toString()),
          updatedAt: Value(now),
        ),
      );
      // Soft delete any older duplicates for the same asset & calendar day
      for (int i = 1; i < existingList.length; i++) {
        await (update(assetPrices)..where((p) => p.id.equals(existingList[i].id))).write(
          AssetPricesCompanion(
            deletedAt: Value(now),
            updatedAt: Value(now),
          ),
        );
      }
    } else {
      await into(assetPrices).insert(
        AssetPricesCompanion.insert(
          id: _uuid.v4(),
          assetId: assetId,
          priceDate: dayStart,
          marketPriceOriginalSatang: effectivePriceOriginalSatang,
          fxRate: fxRate.toString(),
          marketPriceThbSatang: priceThbSatang,
          marketPriceOriginal: Value(unitMarketPrice.toString()),
          marketPriceThb: Value(unitMarketPriceThb.toString()),
          createdAt: now,
          updatedAt: now,
        ),
      );
    }

    if (supersedeFutureDates) {
      await (update(assetPrices)
            ..where((p) =>
                p.assetId.equals(assetId) &
                p.priceDate.isBiggerOrEqualValue(dayEnd) &
                p.deletedAt.isNull()))
          .write(
        AssetPricesCompanion(
          deletedAt: Value(now),
          updatedAt: Value(now),
        ),
      );
    }

    // Also sync the asset's actual currency FX rate into fx_rates table (never overwrite USD with non-USD rates)
    if (syncFxRate && fxRate != Decimal.one) {
      final asset = await getAssetById(assetId);
      final baseCurrency = asset?.currencyCode ?? 'USD';
      if (baseCurrency != 'THB') {
        await recordFxRate(
          baseCurrency: baseCurrency,
          targetCurrency: 'THB',
          rate: fxRate,
          effectiveDate: dayStart,
          note: 'อัปเดตจากราคาตลาดประจำเดือน',
          supersedeFutureDates: supersedeFutureDates,
        );
      }
    }
  }

  Future<AssetPrice?> getLatestPriceForAsset(String assetId) {
    return (select(assetPrices)
          ..where((p) => p.assetId.equals(assetId) & p.deletedAt.isNull())
          ..orderBy([
            (p) => OrderingTerm.desc(p.priceDate),
            (p) => OrderingTerm.desc(p.updatedAt),
            (p) => OrderingTerm.desc(p.createdAt),
            (p) => OrderingTerm.desc(p.id),
          ])
          ..limit(1))
        .getSingleOrNull();
  }

  /// Returns the latest non-deleted price snapshot for every asset in a single query.
  Future<Map<String, AssetPrice>> getLatestPricesForAllAssets() async {
    final rows = await (select(assetPrices)
          ..where((p) => p.deletedAt.isNull())
          ..orderBy([
            (p) => OrderingTerm.desc(p.priceDate),
            (p) => OrderingTerm.desc(p.updatedAt),
            (p) => OrderingTerm.desc(p.createdAt),
            (p) => OrderingTerm.desc(p.id),
          ]))
        .get();
    final map = <String, AssetPrice>{};
    for (final row in rows) {
      map.putIfAbsent(row.assetId, () => row);
    }
    return map;
  }

  /// Returns the most recent price snapshot strictly before [beforeDayStart] for an asset.
  Future<AssetPrice?> getPreviousPriceForAsset(String assetId, DateTime beforeDayStart) {
    return (select(assetPrices)
          ..where((p) =>
              p.assetId.equals(assetId) &
              p.deletedAt.isNull() &
              p.priceDate.isSmallerThanValue(beforeDayStart))
          ..orderBy([
            (p) => OrderingTerm.desc(p.priceDate),
            (p) => OrderingTerm.desc(p.updatedAt),
            (p) => OrderingTerm.desc(p.createdAt),
            (p) => OrderingTerm.desc(p.id),
          ])
          ..limit(1))
        .getSingleOrNull();
  }

  /// Returns true if an asset already has a price snapshot stored for the local calendar day of [day].
  Future<bool> hasPriceForAssetOnDay(String assetId, DateTime day) async {
    final dayStart = DateTime(day.year, day.month, day.day);
    final dayEnd = dayStart.add(const Duration(days: 1));
    final row = await (select(assetPrices)
          ..where((p) =>
              p.assetId.equals(assetId) &
              p.deletedAt.isNull() &
              p.priceDate.isBiggerOrEqualValue(dayStart) &
              p.priceDate.isSmallerThanValue(dayEnd))
          ..limit(1))
        .getSingleOrNull();
    return row != null;
  }

  /// Returns true if ANY asset price snapshot exists for the local calendar day of [day].
  Future<bool> hasAnyAssetPriceOnDay(DateTime day) async {
    final dayStart = DateTime(day.year, day.month, day.day);
    final dayEnd = dayStart.add(const Duration(days: 1));
    final row = await (select(assetPrices)
          ..where((p) =>
              p.deletedAt.isNull() &
              p.priceDate.isBiggerOrEqualValue(dayStart) &
              p.priceDate.isSmallerThanValue(dayEnd))
          ..limit(1))
        .getSingleOrNull();
    return row != null;
  }

  Future<Decimal> getLatestUsdFxRate() async {
    final rateRow = await (select(fxRates)
          ..where((f) => f.baseCurrency.equals('USD') & f.targetCurrency.equals('THB') & f.deletedAt.isNull())
          ..orderBy([
            (f) => OrderingTerm.desc(f.effectiveDate),
            (f) => OrderingTerm.desc(f.updatedAt),
            (f) => OrderingTerm.desc(f.createdAt),
          ])
          ..limit(1))
        .getSingleOrNull();

    if (rateRow != null) {
      final parsed = Decimal.tryParse(rateRow.rate);
      if (parsed != null && parsed > Decimal.zero) {
        return parsed;
      }
    }
    return Decimal.parse('35.000000');
  }

  /// Records or updates a daily FX rate in [fxRates] without duplicating rows for the same calendar day.
  Future<void> recordFxRate({
    required String baseCurrency,
    String targetCurrency = 'THB',
    required Decimal rate,
    required DateTime effectiveDate,
    String? note,
    bool supersedeFutureDates = false,
  }) async {
    if (rate <= Decimal.zero) return;

    final now = DateTime.now();
    final dayStart = DateTime(effectiveDate.year, effectiveDate.month, effectiveDate.day);
    final dayEnd = dayStart.add(const Duration(days: 1));
    final formattedRate = rate.round(scale: 6).toStringAsFixed(6);

    final existingList = await (select(fxRates)
          ..where((f) =>
              f.baseCurrency.equals(baseCurrency) &
              f.targetCurrency.equals(targetCurrency) &
              f.effectiveDate.isBiggerOrEqualValue(dayStart) &
              f.effectiveDate.isSmallerThanValue(dayEnd) &
              f.deletedAt.isNull())
          ..orderBy([
            (f) => OrderingTerm.desc(f.updatedAt),
            (f) => OrderingTerm.desc(f.createdAt),
          ]))
        .get();

    if (existingList.isNotEmpty) {
      final primary = existingList.first;
      await (update(fxRates)..where((f) => f.id.equals(primary.id))).write(
        FxRatesCompanion(
          rate: Value(formattedRate),
          effectiveDate: Value(dayStart),
          note: note != null ? Value(note) : const Value.absent(),
          updatedAt: Value(now),
        ),
      );
      for (int i = 1; i < existingList.length; i++) {
        await (update(fxRates)..where((f) => f.id.equals(existingList[i].id))).write(
          FxRatesCompanion(
            deletedAt: Value(now),
            updatedAt: Value(now),
          ),
        );
      }
    } else {
      await into(fxRates).insert(
        FxRatesCompanion.insert(
          id: _uuid.v4(),
          baseCurrency: baseCurrency,
          targetCurrency: targetCurrency,
          rate: formattedRate,
          effectiveDate: dayStart,
          note: Value(note ?? 'อัปเดตอัตราแลกเปลี่ยนอัตโนมัติ'),
          createdAt: now,
          updatedAt: now,
        ),
      );
    }

    if (supersedeFutureDates) {
      await (update(fxRates)
            ..where((f) =>
                f.baseCurrency.equals(baseCurrency) &
                f.targetCurrency.equals(targetCurrency) &
                f.effectiveDate.isBiggerOrEqualValue(dayEnd) &
                f.deletedAt.isNull()))
          .write(
        FxRatesCompanion(
          deletedAt: Value(now),
          updatedAt: Value(now),
        ),
      );
    }
  }

  // -------------------------------------------------------------
  // 7. PORTFOLIO SUMMARY & AGGREGATES
  // -------------------------------------------------------------

  Future<PortfolioSummary> getPortfolioSummary() async {
    final activeAssets = await getAssets();
    final holdings = <PortfolioAssetHolding>[];
    final uninvestedAssets = <Asset>[];

    if (activeAssets.isEmpty) {
      return const PortfolioSummary(
        totalValueThbSatang: 0,
        totalCostThbSatang: 0,
        totalUnrealizedPriceGainLossThbSatang: 0,
        totalUnrealizedFxGainLossThbSatang: 0,
        totalUnrealizedGainLossThbSatang: 0,
        holdings: [],
        uninvestedAssets: [],
      );
    }

    // Bulk query 1: all open/partially_closed lots
    final allOpenLots = await (select(investmentLots)
          ..where((l) => l.deletedAt.isNull() & l.status.isNotValue('closed')))
        .get();
    final openLotsByAsset = <String, List<InvestmentLot>>{};
    for (final lot in allOpenLots) {
      (openLotsByAsset[lot.assetId] ??= []).add(lot);
    }

    // Bulk query 2: all active asset_prices ordered latest first
    final allActivePrices = await (select(assetPrices)
          ..where((p) => p.deletedAt.isNull())
          ..orderBy([
            (p) => OrderingTerm.desc(p.priceDate),
            (p) => OrderingTerm.desc(p.updatedAt),
            (p) => OrderingTerm.desc(p.createdAt),
            (p) => OrderingTerm.desc(p.id),
          ]))
        .get();
    final latestPriceByAsset = <String, AssetPrice>{};
    final prevPriceByAsset = <String, AssetPrice>{};
    for (final p in allActivePrices) {
      final latest = latestPriceByAsset[p.assetId];
      if (latest == null) {
        latestPriceByAsset[p.assetId] = p;
      } else if (!prevPriceByAsset.containsKey(p.assetId)) {
        final latestDayStart = DateTime(
          latest.priceDate.year,
          latest.priceDate.month,
          latest.priceDate.day,
        );
        if (p.priceDate.isBefore(latestDayStart)) {
          prevPriceByAsset[p.assetId] = p;
        }
      }
    }

    int totalValThb = 0;
    int totalCostThb = 0;
    int totalUnrealizedPriceGainLoss = 0;
    int totalUnrealizedFxGainLoss = 0;

    for (final asset in activeAssets) {
      final lots = openLotsByAsset[asset.id] ?? const <InvestmentLot>[];

      if (lots.isEmpty) {
        uninvestedAssets.add(asset);
        continue;
      }

      Decimal totalQty = Decimal.zero;
      int assetTotalCostThb = 0;

      for (final lot in lots) {
        final remQty = Decimal.parse(lot.remainingQuantity);
        if (remQty > Decimal.zero) {
          totalQty += remQty;
          assetTotalCostThb += lot.remainingCostThbSatang;
        }
      }

      if (totalQty == Decimal.zero) {
        uninvestedAssets.add(asset);
        continue;
      }

      // Get latest market price & previous close snapshot from bulk maps
      final latestPriceRow = latestPriceByAsset[asset.id];
      final prevPriceRow = latestPriceRow != null ? prevPriceByAsset[asset.id] : null;
      Decimal? previousPriceOrig;
      if (prevPriceRow != null) {
        previousPriceOrig = (prevPriceRow.marketPriceOriginal != null
                ? Decimal.tryParse(prevPriceRow.marketPriceOriginal!)
                : null) ??
            (Decimal.fromInt(prevPriceRow.marketPriceOriginalSatang) * Decimal.parse('0.01'));
      }

      final Decimal unitMarketPriceOrig = (latestPriceRow?.marketPriceOriginal != null)
          ? Decimal.parse(latestPriceRow!.marketPriceOriginal!)
          : (latestPriceRow != null
              ? (Decimal.fromInt(latestPriceRow.marketPriceOriginalSatang) * Decimal.parse('0.01'))
              : (lots.last.pricePerUnitOriginal != null
                  ? Decimal.parse(lots.last.pricePerUnitOriginal!)
                  : (Decimal.fromInt(lots.last.costPerUnitOriginalSatang) * Decimal.parse('0.01'))));

      final int currentPriceOrigSatang = (unitMarketPriceOrig * Decimal.fromInt(100)).round().toBigInt().toInt();
      final Decimal currentFx = latestPriceRow != null
          ? Decimal.parse(latestPriceRow.fxRate)
          : Decimal.parse(lots.last.fxRate);

      final currentPriceThb = (unitMarketPriceOrig * currentFx * Decimal.fromInt(100)).round().toBigInt().toInt();
      final currentValThb = (totalQty * unitMarketPriceOrig * currentFx * Decimal.fromInt(100)).round().toBigInt().toInt();

      // Unrealized P&L split per lot:
      int assetUnrealizedPrice = 0;
      int assetUnrealizedFx = 0;

      for (final lot in lots) {
        final remQty = Decimal.parse(lot.remainingQuantity);
        if (remQty <= Decimal.zero) continue;

        final lotBuyFx = Decimal.parse(lot.fxRate);
        final Decimal lotUnitPriceOrig = lot.pricePerUnitOriginal != null
            ? Decimal.parse(lot.pricePerUnitOriginal!)
            : (Decimal.fromInt(lot.costPerUnitOriginalSatang) * Decimal.parse('0.01'));

        final priceDiffOrig = unitMarketPriceOrig - lotUnitPriceOrig;

        // Price P&L = (P_market - P_buy) * Q * R_buy
        final pPnl = (priceDiffOrig * remQty * lotBuyFx * Decimal.fromInt(100)).round().toBigInt().toInt();
        // FX P&L = P_market * Q * (R_current - R_buy)
        final fxPnl = (unitMarketPriceOrig * remQty * (currentFx - lotBuyFx) * Decimal.fromInt(100)).round().toBigInt().toInt();

        assetUnrealizedPrice += pPnl;
        assetUnrealizedFx += fxPnl;
      }

      final holding = PortfolioAssetHolding(
        asset: asset,
        totalQuantity: totalQty,
        totalCostThbSatang: assetTotalCostThb,
        currentPriceOriginalSatang: currentPriceOrigSatang,
        currentPriceOriginal: unitMarketPriceOrig,
        previousPriceOriginal: previousPriceOrig,
        previousPriceDate: prevPriceRow?.priceDate,
        currentPriceDate: latestPriceRow?.priceDate,
        currentFxRate: currentFx,
        currentPriceThbSatang: currentPriceThb,
        currentValueThbSatang: currentValThb,
        unrealizedPriceGainLossThbSatang: assetUnrealizedPrice,
        unrealizedFxGainLossThbSatang: assetUnrealizedFx,
        totalUnrealizedGainLossThbSatang: currentValThb - assetTotalCostThb,
      );

      holdings.add(holding);
      totalValThb += currentValThb;
      totalCostThb += assetTotalCostThb;
      totalUnrealizedPriceGainLoss += assetUnrealizedPrice;
      totalUnrealizedFxGainLoss += assetUnrealizedFx;
    }

    return PortfolioSummary(
      totalValueThbSatang: totalValThb,
      totalCostThbSatang: totalCostThb,
      totalUnrealizedPriceGainLossThbSatang: totalUnrealizedPriceGainLoss,
      totalUnrealizedFxGainLossThbSatang: totalUnrealizedFxGainLoss,
      totalUnrealizedGainLossThbSatang: totalValThb - totalCostThb,
      holdings: holdings,
      uninvestedAssets: uninvestedAssets,
    );
  }

  // -------------------------------------------------------------
  // 8. REALIZED GAIN/LOSS GROUPED BY YEAR
  // -------------------------------------------------------------

  Future<List<RealizedGainLossYearSummary>> getRealizedGainLossByYear() async {
    final allSales = await (select(investmentSales)
          ..where((s) => s.deletedAt.isNull())
          ..orderBy([(s) => OrderingTerm.desc(s.sellDate)]))
        .get();

    final allLots = await (select(investmentLots)
          ..where((l) => l.deletedAt.isNull())
          ..orderBy([(l) => OrderingTerm.desc(l.buyDate)]))
        .get();

    final allAssets = await getAssets();
    final assetMap = {for (final a in allAssets) a.id: a};
    final lotMap = {for (final l in allLots) l.id: l};

    // Single-pass grouping by year and assetId
    final salesByYearAndAsset = <int, Map<String, List<InvestmentSale>>>{};
    final lotsByYearAndAsset = <int, Map<String, List<InvestmentLot>>>{};
    final years = <int>{};

    final yearRealized = <int, int>{};
    final yearPricePnl = <int, int>{};
    final yearFxPnl = <int, int>{};
    final yearFee = <int, int>{};
    final yearCost = <int, int>{};
    final yearSellPrice = <int, int>{};
    final yearBuyCost = <int, int>{};
    final yearAssetIds = <int, Set<String>>{};

    for (final s in allSales) {
      final y = s.sellDate.year;
      years.add(y);
      yearRealized[y] = (yearRealized[y] ?? 0) + s.realizedGainLossThbSatang;
      yearPricePnl[y] = (yearPricePnl[y] ?? 0) + s.priceGainLossThbSatang;
      yearFxPnl[y] = (yearFxPnl[y] ?? 0) + s.fxGainLossThbSatang;
      yearFee[y] = (yearFee[y] ?? 0) + s.feeThbSatang;
      yearCost[y] = (yearCost[y] ?? 0) + s.costThbSatang;
      yearSellPrice[y] = (yearSellPrice[y] ?? 0) + s.sellPriceThbSatang;

      final lot = lotMap[s.lotId];
      if (lot != null) {
        (yearAssetIds[y] ??= <String>{}).add(lot.assetId);
        final byAsset = salesByYearAndAsset[y] ??= <String, List<InvestmentSale>>{};
        (byAsset[lot.assetId] ??= <InvestmentSale>[]).add(s);
      }
    }

    for (final l in allLots) {
      final y = l.buyDate.year;
      years.add(y);
      yearBuyCost[y] = (yearBuyCost[y] ?? 0) + l.totalCostThbSatang;
      (yearAssetIds[y] ??= <String>{}).add(l.assetId);
      final byAsset = lotsByYearAndAsset[y] ??= <String, List<InvestmentLot>>{};
      (byAsset[l.assetId] ??= <InvestmentLot>[]).add(l);
    }

    final result = <RealizedGainLossYearSummary>[];
    for (final year in years) {
      final assetIds = yearAssetIds[year] ?? const <String>{};
      final salesByAsset = salesByYearAndAsset[year] ?? const <String, List<InvestmentSale>>{};
      final lotsByAsset = lotsByYearAndAsset[year] ?? const <String, List<InvestmentLot>>{};

      final assetSummaries = <RealizedGainLossAssetSummary>[];
      for (final assetId in assetIds) {
        final asset = assetMap[assetId];
        if (asset == null) continue;

        final assetSales = salesByAsset[assetId] ?? const <InvestmentSale>[];
        final assetBuys = lotsByAsset[assetId] ?? const <InvestmentLot>[];

        Decimal qtySold = Decimal.zero;
        int aCost = 0;
        int aSellPrice = 0;
        int aRealized = 0;
        int aPricePnl = 0;
        int aFxPnl = 0;
        int aFee = 0;

        for (final s in assetSales) {
          qtySold += Decimal.parse(s.quantitySold);
          aCost += s.costThbSatang;
          aSellPrice += s.sellPriceThbSatang;
          aRealized += s.realizedGainLossThbSatang;
          aPricePnl += s.priceGainLossThbSatang;
          aFxPnl += s.fxGainLossThbSatang;
          aFee += s.feeThbSatang;
        }

        Decimal qtyBought = Decimal.zero;
        int aBuyCost = 0;
        for (final l in assetBuys) {
          qtyBought += Decimal.parse(l.quantity);
          aBuyCost += l.totalCostThbSatang;
        }

        assetSummaries.add(RealizedGainLossAssetSummary(
          asset: asset,
          quantitySold: qtySold,
          quantityBought: qtyBought,
          netQuantity: qtyBought - qtySold,
          totalCostThbSatang: aCost,
          totalSellPriceThbSatang: aSellPrice,
          realizedGainLossThbSatang: aRealized,
          priceGainLossThbSatang: aPricePnl,
          fxGainLossThbSatang: aFxPnl,
          feeThbSatang: aFee,
          totalBuyCostThbSatang: aBuyCost,
        ));
      }

      assetSummaries.sort((a, b) {
        final aHasSale = a.quantitySold > Decimal.zero;
        final bHasSale = b.quantitySold > Decimal.zero;
        if (aHasSale != bHasSale) return aHasSale ? -1 : 1;
        return a.asset.symbol.compareTo(b.asset.symbol);
      });

      result.add(RealizedGainLossYearSummary(
        year: year,
        totalRealizedGainLossThbSatang: yearRealized[year] ?? 0,
        totalPriceGainLossThbSatang: yearPricePnl[year] ?? 0,
        totalFxGainLossThbSatang: yearFxPnl[year] ?? 0,
        totalFeeThbSatang: yearFee[year] ?? 0,
        totalCostThbSatang: yearCost[year] ?? 0,
        totalSellPriceThbSatang: yearSellPrice[year] ?? 0,
        totalBuyCostThbSatang: yearBuyCost[year] ?? 0,
        assetSummaries: assetSummaries,
      ));
    }

    result.sort((a, b) => b.year.compareTo(a.year));
    return result;
  }

  /// คำนวณยอดรวมกำไร/ขาดทุนที่รับรู้จริง (Realized Capital Gain/Loss), ยอดขาย, และต้นทุน ในช่วงเวลาที่กำหนด
  Future<({int totalRealizedGainLossThbSatang, int totalSellPriceThbSatang, int totalCostThbSatang})>
      getRealizedGainLossForPeriod(DateTime start, DateTime end) async {
    final sales = await (select(investmentSales)
          ..where((s) =>
              s.deletedAt.isNull() &
              s.sellDate.isBiggerOrEqualValue(start) &
              s.sellDate.isSmallerOrEqualValue(end)))
        .get();

    int totalRealized = 0;
    int totalSellPrice = 0;
    int totalCost = 0;
    for (final s in sales) {
      totalRealized += s.realizedGainLossThbSatang;
      totalSellPrice += s.sellPriceThbSatang;
      totalCost += s.costThbSatang;
    }
    return (
      totalRealizedGainLossThbSatang: totalRealized,
      totalSellPriceThbSatang: totalSellPrice,
      totalCostThbSatang: totalCost,
    );
  }

  Future<List<InvestmentTradeRecord>> getInvestmentTrades({int? limit}) async {
    final query = select(transactions)
      ..where((t) =>
          t.deletedAt.isNull() &
          (t.tag.like('investment_buy:%') | t.tag.like('investment_sell:%')))
      ..orderBy([(t) => OrderingTerm.desc(t.transactionDate), (t) => OrderingTerm.desc(t.createdAt)]);

    if (limit != null) {
      query.limit(limit);
    }

    final txRows = await query.get();
    if (txRows.isEmpty) return [];

    final allAssets = await getAssets();
    final assetMap = {for (final a in allAssets) a.id: a};

    final allAccounts = await (select(accounts)..where((a) => a.deletedAt.isNull())).get();
    final accountMap = {for (final acc in allAccounts) acc.id: acc};

    final allLots = await (select(investmentLots)..where((l) => l.deletedAt.isNull())).get();
    final lotByTxMap = {for (final l in allLots) l.buyTransactionId: l};

    final allSales = await (select(investmentSales)..where((s) => s.deletedAt.isNull())).get();
    final salesByTxMap = <String, List<InvestmentSale>>{};
    for (final s in allSales) {
      salesByTxMap.putIfAbsent(s.sellTransactionId, () => []).add(s);
    }

    final records = <InvestmentTradeRecord>[];

    for (final tx in txRows) {
      final tag = tx.tag ?? '';
      final isBuy = tag.startsWith('investment_buy:');
      final isSell = tag.startsWith('investment_sell:');
      final assetId = isBuy
          ? tag.substring('investment_buy:'.length)
          : (isSell ? tag.substring('investment_sell:'.length) : '');

      final asset = assetMap[assetId];
      final accountId = isBuy ? tx.sourceAccountId : tx.destinationAccountId;
      final acc = accountId != null ? accountMap[accountId] : null;

      Decimal qty = Decimal.zero;
      int priceOriginalSatang = 0;
      int? costThbSatang;
      int? realizedGainLoss;

      Decimal? pricePerUnitOriginal;

      if (isBuy) {
        final lot = lotByTxMap[tx.id];
        if (lot != null) {
          qty = Decimal.parse(lot.quantity);
          priceOriginalSatang = lot.costPerUnitOriginalSatang;
          if (lot.pricePerUnitOriginal != null) {
            pricePerUnitOriginal = Decimal.tryParse(lot.pricePerUnitOriginal!);
          }
        } else if (tx.amountOriginalSatang > 0) {
          priceOriginalSatang = tx.amountOriginalSatang;
          qty = Decimal.one;
        }
      } else if (isSell) {
        final sales = salesByTxMap[tx.id] ?? [];
        if (sales.isNotEmpty) {
          int sumCost = 0;
          int sumRealized = 0;
          for (final s in sales) {
            qty += Decimal.parse(s.quantitySold);
            sumCost += s.costThbSatang;
            sumRealized += s.realizedGainLossThbSatang;
          }
          costThbSatang = sumCost;
          realizedGainLoss = sumRealized;
          if (qty > Decimal.zero) {
            final priceDec = (Decimal.fromInt(tx.amountOriginalSatang) / qty).toDecimal(scaleOnInfinitePrecision: 2);
            priceOriginalSatang = priceDec.round().toBigInt().toInt();
            pricePerUnitOriginal = (Decimal.fromInt(tx.amountOriginalSatang) / (qty * Decimal.fromInt(100))).toDecimal(scaleOnInfinitePrecision: 4);
          }
        }
      }

      records.add(InvestmentTradeRecord(
        id: tx.id,
        tradeDate: tx.transactionDate,
        tradeType: isBuy ? 'buy' : 'sell',
        asset: asset,
        quantity: qty,
        priceOriginalSatang: priceOriginalSatang,
        pricePerUnitOriginal: pricePerUnitOriginal,
        currencyCode: tx.currencyCode,
        fxRate: Decimal.tryParse(tx.fxRate) ?? Decimal.one,
        totalThbSatang: tx.amountThbSatang,
        feeThbSatang: tx.feeThbSatang,
        costThbSatang: costThbSatang,
        realizedGainLossThbSatang: realizedGainLoss,
        accountName: acc?.name,
        note: tx.note,
      ));
    }

    return records;
  }

  Future<List<InvestmentSale>> getSalesForSellTransaction(String sellTransactionId) {
    return (select(investmentSales)
          ..where((s) => s.sellTransactionId.equals(sellTransactionId) & s.deletedAt.isNull())
          ..orderBy([(s) => OrderingTerm.asc(s.createdAt)]))
        .get();
  }

  Future<List<InvestmentLot>> getAllLotsForAsset(String assetId) {
    return (select(investmentLots)
          ..where((l) => l.assetId.equals(assetId) & l.deletedAt.isNull())
          ..orderBy([(l) => OrderingTerm.asc(l.buyDate), (l) => OrderingTerm.asc(l.createdAt)]))
        .get();
  }

  /// Audits all active investment lots and verifies that their buy transactions exist in the ledger.
  /// If any orphan lots are found (e.g. due to deduplication or sync gaps),
  /// restores their corresponding ledger transactions to ensure Dime! USD / asset accounts reflect accurate records.
  Future<InvestmentAuditResult> auditAndReconcileInvestments() async {
    final activeLots = await (select(investmentLots)..where((l) => l.deletedAt.isNull())).get();
    if (activeLots.isEmpty) {
      return const InvestmentAuditResult(
        orphanLotsFound: 0,
        restoredTransactions: 0,
        restoredSymbols: [],
      );
    }

    final buyTxIds = activeLots.map((l) => l.buyTransactionId).toSet().toList();
    final existingTxs = await (select(transactions)
          ..where((t) => t.id.isIn(buyTxIds) & t.deletedAt.isNull()))
        .get();
    final existingTxIds = existingTxs.map((t) => t.id).toSet();

    final orphanLots = activeLots.where((l) => !existingTxIds.contains(l.buyTransactionId)).toList();
    if (orphanLots.isEmpty) {
      return const InvestmentAuditResult(
        orphanLotsFound: 0,
        restoredTransactions: 0,
        restoredSymbols: [],
      );
    }

    // Resolve accounts and categories
    final allAccounts = await (select(accounts)..where((a) => a.deletedAt.isNull())).get();
    final dimeUsd = allAccounts.where((a) =>
        a.id == '00000000-0000-4000-8000-000000000005' ||
        a.name.trim().toLowerCase() == 'dime! usd' ||
        a.name.trim().toLowerCase() == 'dime usd'
    ).firstOrNull;

    final allAssets = await (select(assets)..where((a) => a.deletedAt.isNull())).get();
    final assetMap = {for (final a in allAssets) a.id: a};

    final investmentCategory = await attachedDatabase.categoriesDao.getOrCreateInvestmentExpenseCategory();
    final restoredSymbols = <String>{};
    int restoredCount = 0;
    final now = DateTime.now();

    for (final lot in orphanLots) {
      final asset = assetMap[lot.assetId];
      final symbol = asset?.symbol ?? 'ASSET';
      final currency = asset?.currencyCode ?? 'USD';

      // Determine target account: asset default account -> Dime! USD -> first available offshore/fcd account -> first account
      final targetAccountId = asset?.defaultAccountId ??
          dimeUsd?.id ??
          allAccounts.where((a) => a.currencyCode == currency).firstOrNull?.id ??
          allAccounts.firstOrNull?.id;

      final qty = Decimal.tryParse(lot.quantity) ?? Decimal.zero;
      final fx = Decimal.tryParse(lot.fxRate) ?? Decimal.one;

      int amountOriginalSatang = 0;
      if (lot.pricePerUnitOriginal != null) {
        final p = Decimal.tryParse(lot.pricePerUnitOriginal!) ?? Decimal.zero;
        amountOriginalSatang = (qty * p * Decimal.fromInt(100)).round().toBigInt().toInt();
      } else {
        amountOriginalSatang = (qty * Decimal.fromInt(lot.costPerUnitOriginalSatang)).round().toBigInt().toInt();
      }

      int amountThbSatang = lot.totalCostThbSatang > 0
          ? lot.totalCostThbSatang
          : (Decimal.fromInt(amountOriginalSatang) * fx).round().toBigInt().toInt();

      final restoredTx = TransactionsCompanion.insert(
        id: lot.buyTransactionId,
        transactionType: 'expense',
        categoryId: Value(investmentCategory.id),
        assetId: Value(lot.assetId),
        sourceAccountId: Value(targetAccountId),
        amountOriginalSatang: amountOriginalSatang,
        currencyCode: currency,
        fxRate: Value(fx.toString()),
        amountThbSatang: amountThbSatang,
        feeThbSatang: Value(lot.feeThbSatang),
        transactionDate: lot.buyDate,
        tag: Value('investment_buy:${lot.assetId}'),
        note: Value('ซื้อ $symbol $qty หน่วย (Restored Trade)'),
        createdAt: now,
        updatedAt: now,
      );

      await into(transactions).insert(restoredTx, mode: InsertMode.insertOrReplace);
      restoredSymbols.add(symbol);
      restoredCount++;
    }

    return InvestmentAuditResult(
      orphanLotsFound: orphanLots.length,
      restoredTransactions: restoredCount,
      restoredSymbols: restoredSymbols.toList(),
    );
  }
}

class InvestmentAuditResult {
  final int orphanLotsFound;
  final int restoredTransactions;
  final List<String> restoredSymbols;

  const InvestmentAuditResult({
    required this.orphanLotsFound,
    required this.restoredTransactions,
    required this.restoredSymbols,
  });
}

