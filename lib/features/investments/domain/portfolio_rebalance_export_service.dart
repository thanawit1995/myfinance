import 'dart:io';
import 'package:decimal/decimal.dart';
import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/daos/accounts_dao.dart';
import '../../../core/database/daos/investments_dao.dart';
import '../../../core/services/web_db_helper/web_db_helper.dart';

class PortfolioExportCashBucket {
  final String code; // 'CASH-THB', 'CASH-FCD', 'CASH-OFFSHORE'
  final String nameTh;
  final String nameEn;
  final String currencyCode;
  final int nativeBalanceSatang;
  final Decimal fxRate;
  final int thbValueSatang;
  final int accountCount;

  const PortfolioExportCashBucket({
    required this.code,
    required this.nameTh,
    required this.nameEn,
    required this.currencyCode,
    required this.nativeBalanceSatang,
    required this.fxRate,
    required this.thbValueSatang,
    required this.accountCount,
  });

  String label(bool isThai) => isThai ? nameTh : nameEn;
}

class PortfolioRebalanceItem {
  final String symbol;
  final String name;
  final String assetClassCode;
  final String assetClassLabel;
  final String subPortfolioName;
  final String currencyCode;
  final bool isCash;
  final Decimal quantity;
  final Decimal? avgCostOrig;
  final int avgCostThbSatang;
  final Decimal currentPriceOrig;
  final int currentPriceThbSatang;
  final Decimal fxRate;
  final int totalCostThbSatang;
  final int currentValueThbSatang;
  final double weightPercent;
  final int unrealizedPricePnlSatang;
  final int unrealizedFxPnlSatang;
  final int totalUnrealizedPnlSatang;
  final double returnPercent;
  final String? market;
  final DateTime? lastPriceDate;

  const PortfolioRebalanceItem({
    required this.symbol,
    required this.name,
    required this.assetClassCode,
    required this.assetClassLabel,
    required this.subPortfolioName,
    required this.currencyCode,
    required this.isCash,
    required this.quantity,
    this.avgCostOrig,
    required this.avgCostThbSatang,
    required this.currentPriceOrig,
    required this.currentPriceThbSatang,
    required this.fxRate,
    required this.totalCostThbSatang,
    required this.currentValueThbSatang,
    required this.weightPercent,
    required this.unrealizedPricePnlSatang,
    required this.unrealizedFxPnlSatang,
    required this.totalUnrealizedPnlSatang,
    required this.returnPercent,
    this.market,
    this.lastPriceDate,
  });
}

class PortfolioAllocationGroup {
  final String key;
  final String label;
  final int itemCount;
  final int valueThbSatang;
  final double weightPercent;

  const PortfolioAllocationGroup({
    required this.key,
    required this.label,
    required this.itemCount,
    required this.valueThbSatang,
    required this.weightPercent,
  });
}

class PortfolioRebalanceSnapshot {
  final DateTime generatedAt;
  final String scopeLabel;
  final bool includeCash;
  final int investedValueThbSatang;
  final int investedCostThbSatang;
  final int cashValueThbSatang;
  final int totalValueThbSatang;
  final int totalUnrealizedPricePnlSatang;
  final int totalUnrealizedFxPnlSatang;
  final int totalUnrealizedPnlSatang;
  final List<PortfolioRebalanceItem> items;
  final List<PortfolioExportCashBucket> cashBuckets;
  final List<PortfolioAllocationGroup> byAssetClass;
  final List<PortfolioAllocationGroup> byCurrency;
  final List<PortfolioAllocationGroup> bySubPortfolio;
  final int stalePriceAssetCount;

  const PortfolioRebalanceSnapshot({
    required this.generatedAt,
    required this.scopeLabel,
    required this.includeCash,
    required this.investedValueThbSatang,
    required this.investedCostThbSatang,
    required this.cashValueThbSatang,
    required this.totalValueThbSatang,
    required this.totalUnrealizedPricePnlSatang,
    required this.totalUnrealizedFxPnlSatang,
    required this.totalUnrealizedPnlSatang,
    required this.items,
    required this.cashBuckets,
    required this.byAssetClass,
    required this.byCurrency,
    required this.bySubPortfolio,
    required this.stalePriceAssetCount,
  });

  int get assetCount => items.where((i) => !i.isCash).length;
}

class PortfolioRebalanceExportService {
  static const String unassignedPortfolioKey = '__unassigned__';

  /// Loads portfolio holdings and optional Cash/FCD/Offshore buckets from SQLite (read-only).
  static Future<PortfolioRebalanceSnapshot> loadFromDatabase({
    required InvestmentsDao investmentsDao,
    required AccountsDao accountsDao,
    String? portfolioFilterId,
    required bool includeCash,
    required bool isThai,
    DateTime? nowOverride,
  }) async {
    final now = nowOverride ?? DateTime.now();

    final topResults = await Future.wait<dynamic>([
      investmentsDao.getPortfolioSummary(),
      investmentsDao.getAllPortfolios(),
      if (includeCash) accountsDao.getActiveAccounts(),
    ]);

    final summary = topResults[0] as PortfolioSummary;
    final portfolios = topResults[1] as List<InvestmentPortfolio>;
    final portfolioNameById = {for (final p in portfolios) p.id: p.name};

    final cashBuckets = <PortfolioExportCashBucket>[];
    if (includeCash) {
      final activeAccounts = topResults[2] as List<Account>;
      final nonCardAccounts = activeAccounts
          .where((a) => a.accountType != 'credit_card')
          .toList();

      final breakdowns = nonCardAccounts.isEmpty
          ? const <({int nativeBalanceSatang, int thbEquivalentSatang, Decimal fxRate})>[]
          : await Future.wait(
              nonCardAccounts.map((a) => accountsDao.getAccountBalanceBreakdown(a.id)),
            );

      int thbTotal = 0;
      int thbCount = 0;

      int fcdThbTotal = 0;
      int fcdNativeTotal = 0;
      int fcdCount = 0;
      final fcdCurrencies = <String>{};
      Decimal fcdLastFx = Decimal.one;

      int offThbTotal = 0;
      int offNativeTotal = 0;
      int offCount = 0;
      final offCurrencies = <String>{};
      Decimal offLastFx = Decimal.one;

      for (var i = 0; i < nonCardAccounts.length; i++) {
        final acc = nonCardAccounts[i];
        final bd = breakdowns[i];
        if (bd.thbEquivalentSatang <= 0) continue;

        final isOffshore = !acc.isDomestic || acc.accountType == 'offshore';
        final isFcd = acc.isDomestic && acc.accountType == 'fcd';

        if (isOffshore) {
          offThbTotal += bd.thbEquivalentSatang;
          offNativeTotal += bd.nativeBalanceSatang;
          offCount++;
          offCurrencies.add(acc.currencyCode);
          offLastFx = bd.fxRate;
        } else if (isFcd) {
          fcdThbTotal += bd.thbEquivalentSatang;
          fcdNativeTotal += bd.nativeBalanceSatang;
          fcdCount++;
          fcdCurrencies.add(acc.currencyCode);
          fcdLastFx = bd.fxRate;
        } else {
          thbTotal += bd.thbEquivalentSatang;
          thbCount++;
        }
      }

      if (thbTotal > 0) {
        cashBuckets.add(PortfolioExportCashBucket(
          code: 'CASH-THB',
          nameTh: 'เงินสด / บัญชีธนาคารไทย',
          nameEn: 'Domestic Cash / THB Bank',
          currencyCode: 'THB',
          nativeBalanceSatang: thbTotal,
          fxRate: Decimal.one,
          thbValueSatang: thbTotal,
          accountCount: thbCount,
        ));
      }
      if (fcdThbTotal > 0) {
        final singleCcy = fcdCurrencies.length == 1;
        cashBuckets.add(PortfolioExportCashBucket(
          code: 'CASH-FCD',
          nameTh: 'เงินฝากสกุลต่างประเทศในไทย (FCD)',
          nameEn: 'Domestic FCD Accounts',
          currencyCode: singleCcy ? fcdCurrencies.first : 'MULTI',
          nativeBalanceSatang: singleCcy ? fcdNativeTotal : fcdThbTotal,
          fxRate: singleCcy ? fcdLastFx : Decimal.one,
          thbValueSatang: fcdThbTotal,
          accountCount: fcdCount,
        ));
      }
      if (offThbTotal > 0) {
        final singleCcy = offCurrencies.length == 1;
        cashBuckets.add(PortfolioExportCashBucket(
          code: 'CASH-OFFSHORE',
          nameTh: 'เงินสดรอลงทุนในบัญชีต่างประเทศ',
          nameEn: 'Offshore Uninvested Cash',
          currencyCode: singleCcy ? offCurrencies.first : 'MULTI',
          nativeBalanceSatang: singleCcy ? offNativeTotal : offThbTotal,
          fxRate: singleCcy ? offLastFx : Decimal.one,
          thbValueSatang: offThbTotal,
          accountCount: offCount,
        ));
      }
    }

    String scopeLabel;
    if (portfolioFilterId == null) {
      scopeLabel = isThai ? 'ทั้งพอร์ตรวม' : 'All Portfolios';
    } else if (portfolioFilterId == unassignedPortfolioKey) {
      scopeLabel = isThai ? 'ทั่วไป (ไม่มีพอร์ต)' : 'Unassigned';
    } else {
      final pName = portfolioNameById[portfolioFilterId] ?? (isThai ? 'ไม่พบพอร์ต' : 'Unknown');
      scopeLabel = pName;
    }

    final filteredHoldings = summary.holdings.where((h) {
      if (portfolioFilterId == null) return true;
      if (portfolioFilterId == unassignedPortfolioKey) {
        return h.asset.portfolioId == null || h.asset.portfolioId!.isEmpty;
      }
      return h.asset.portfolioId == portfolioFilterId;
    }).toList();

    return buildSnapshot(
      holdings: filteredHoldings,
      portfolioNameById: portfolioNameById,
      cashBuckets: cashBuckets,
      scopeLabel: scopeLabel,
      includeCash: includeCash,
      isThai: isThai,
      generatedAt: now,
    );
  }

  /// Pure deterministic snapshot builder (easy to unit test).
  static PortfolioRebalanceSnapshot buildSnapshot({
    required List<PortfolioAssetHolding> holdings,
    required Map<String, String> portfolioNameById,
    required List<PortfolioExportCashBucket> cashBuckets,
    required String scopeLabel,
    required bool includeCash,
    required bool isThai,
    DateTime? generatedAt,
  }) {
    final now = generatedAt ?? DateTime.now();
    final activeCashBuckets = includeCash
        ? cashBuckets.where((c) => c.thbValueSatang > 0).toList()
        : const <PortfolioExportCashBucket>[];

    int investedVal = 0;
    int investedCost = 0;
    int totalPricePnl = 0;
    int totalFxPnl = 0;
    int staleCount = 0;

    for (final h in holdings) {
      investedVal += h.currentValueThbSatang;
      investedCost += h.totalCostThbSatang;
      totalPricePnl += h.unrealizedPriceGainLossThbSatang;
      totalFxPnl += h.unrealizedFxGainLossThbSatang;
      if (h.currentPriceDate == null ||
          now.difference(h.currentPriceDate!.toLocal()).inDays > 7) {
        staleCount++;
      }
    }

    int cashVal = 0;
    for (final b in activeCashBuckets) {
      cashVal += b.thbValueSatang;
    }

    final totalVal = investedVal + cashVal;
    double weightOf(int satang) => totalVal > 0 ? (satang / totalVal) * 100.0 : 0.0;

    final rawItems = <PortfolioRebalanceItem>[];

    for (final h in holdings) {
      final qty = h.totalQuantity;
      final avgCostThbSatang = qty > Decimal.zero
          ? (Decimal.fromInt(h.totalCostThbSatang) / qty)
              .toDecimal(scaleOnInfinitePrecision: 8)
              .round()
              .toBigInt()
              .toInt()
          : 0;
      final Decimal? avgCostOrig = (qty > Decimal.zero && h.currentFxRate > Decimal.zero)
          ? ((Decimal.fromInt(h.totalCostThbSatang) / Decimal.fromInt(100))
                  .toDecimal(scaleOnInfinitePrecision: 10) /
              (qty * h.currentFxRate))
              .toDecimal(scaleOnInfinitePrecision: 8)
          : null;
      final priceOrig = h.currentPriceOriginal ??
          (Decimal.fromInt(h.currentPriceOriginalSatang) * Decimal.parse('0.01'));
      final retPct = h.totalCostThbSatang > 0
          ? (h.totalUnrealizedGainLossThbSatang / h.totalCostThbSatang) * 100.0
          : 0.0;
      final subPort = (h.asset.portfolioId != null && h.asset.portfolioId!.isNotEmpty)
          ? (portfolioNameById[h.asset.portfolioId!] ?? (isThai ? 'ทั่วไป' : 'Unassigned'))
          : (isThai ? 'ทั่วไป' : 'Unassigned');

      rawItems.add(PortfolioRebalanceItem(
        symbol: h.asset.symbol,
        name: h.asset.name,
        assetClassCode: h.asset.assetType,
        assetClassLabel: assetTypeLabel(h.asset.assetType, isThai),
        subPortfolioName: subPort,
        currencyCode: h.asset.currencyCode,
        isCash: false,
        quantity: qty,
        avgCostOrig: avgCostOrig,
        avgCostThbSatang: avgCostThbSatang,
        currentPriceOrig: priceOrig,
        currentPriceThbSatang: h.currentPriceThbSatang,
        fxRate: h.currentFxRate,
        totalCostThbSatang: h.totalCostThbSatang,
        currentValueThbSatang: h.currentValueThbSatang,
        weightPercent: weightOf(h.currentValueThbSatang),
        unrealizedPricePnlSatang: h.unrealizedPriceGainLossThbSatang,
        unrealizedFxPnlSatang: h.unrealizedFxGainLossThbSatang,
        totalUnrealizedPnlSatang: h.totalUnrealizedGainLossThbSatang,
        returnPercent: retPct,
        market: h.asset.market,
        lastPriceDate: h.currentPriceDate,
      ));
    }

    for (final b in activeCashBuckets) {
      final qtyDecimal = (Decimal.fromInt(b.thbValueSatang) * Decimal.parse('0.01'));
      rawItems.add(PortfolioRebalanceItem(
        symbol: b.code,
        name: b.label(isThai),
        assetClassCode: 'cash',
        assetClassLabel: isThai ? 'เงินสด / สภาพคล่อง' : 'Cash & Liquidity',
        subPortfolioName: isThai ? 'เงินสด' : 'Cash',
        currencyCode: b.currencyCode,
        isCash: true,
        quantity: qtyDecimal,
        avgCostOrig: Decimal.one,
        avgCostThbSatang: 100,
        currentPriceOrig: Decimal.one,
        currentPriceThbSatang: 100,
        fxRate: b.fxRate,
        totalCostThbSatang: b.thbValueSatang,
        currentValueThbSatang: b.thbValueSatang,
        weightPercent: weightOf(b.thbValueSatang),
        unrealizedPricePnlSatang: 0,
        unrealizedFxPnlSatang: 0,
        totalUnrealizedPnlSatang: 0,
        returnPercent: 0.0,
      ));
    }

    rawItems.sort((a, b) => b.currentValueThbSatang.compareTo(a.currentValueThbSatang));

    List<PortfolioAllocationGroup> buildGroups(
      String Function(PortfolioRebalanceItem) keyFn,
      String Function(PortfolioRebalanceItem) labelFn,
    ) {
      final valueByKey = <String, int>{};
      final countByKey = <String, int>{};
      final labelByKey = <String, String>{};
      for (final item in rawItems) {
        final k = keyFn(item);
        valueByKey[k] = (valueByKey[k] ?? 0) + item.currentValueThbSatang;
        countByKey[k] = (countByKey[k] ?? 0) + 1;
        labelByKey.putIfAbsent(k, () => labelFn(item));
      }
      final groups = valueByKey.entries
          .map((e) => PortfolioAllocationGroup(
                key: e.key,
                label: labelByKey[e.key] ?? e.key,
                itemCount: countByKey[e.key] ?? 0,
                valueThbSatang: e.value,
                weightPercent: weightOf(e.value),
              ))
          .toList()
        ..sort((a, b) => b.valueThbSatang.compareTo(a.valueThbSatang));
      return groups;
    }

    return PortfolioRebalanceSnapshot(
      generatedAt: now,
      scopeLabel: scopeLabel,
      includeCash: includeCash,
      investedValueThbSatang: investedVal,
      investedCostThbSatang: investedCost,
      cashValueThbSatang: cashVal,
      totalValueThbSatang: totalVal,
      totalUnrealizedPricePnlSatang: totalPricePnl,
      totalUnrealizedFxPnlSatang: totalFxPnl,
      totalUnrealizedPnlSatang: investedVal - investedCost,
      items: rawItems,
      cashBuckets: activeCashBuckets,
      byAssetClass: buildGroups((i) => i.assetClassCode, (i) => i.assetClassLabel),
      byCurrency: buildGroups((i) => i.currencyCode, (i) => i.currencyCode),
      bySubPortfolio: buildGroups((i) => i.subPortfolioName, (i) => i.subPortfolioName),
      stalePriceAssetCount: staleCount,
    );
  }

  static String assetTypeLabel(String type, bool isThai) {
    switch (type) {
      case 'thai_stock':
      case 'stock_th':
        return isThai ? 'หุ้นไทย' : 'Thai Stock';
      case 'foreign_stock':
      case 'stock_us':
        return isThai ? 'หุ้นต่างประเทศ' : 'Foreign Stock';
      case 'etf':
        return 'ETF';
      case 'mutual_fund':
        return isThai ? 'กองทุนรวม' : 'Mutual Fund';
      case 'gpf':
        return isThai ? 'กบข.' : 'GPF';
      case 'gold':
        return isThai ? 'ทองคำ' : 'Gold';
      case 'crypto':
        return isThai ? 'คริปโต' : 'Crypto';
      case 'bond':
        return isThai ? 'พันธบัตร/หุ้นกู้' : 'Bond';
      case 'cash':
        return isThai ? 'เงินสด / สภาพคล่อง' : 'Cash & Liquidity';
      default:
        return type;
    }
  }

  /// Generates a 3-sheet Excel workbook (.xlsx) with live Rebalance Planner formulas.
  ///
  /// NOTE: OOXML `<f>` elements in `excel 4.0.6` expect formulas WITHOUT a leading `=`.
  static Uint8List buildRebalanceExcelBytes(
    PortfolioRebalanceSnapshot snapshot, {
    required bool isThai,
  }) {
    final excel = Excel.createExcel();
    const defaultSheet = 'Sheet1';
    final dateFmt = DateFormat('yyyy-MM-dd HH:mm');
    final dayFmt = DateFormat('yyyy-MM-dd');

    final headerStyle = CellStyle(
      bold: true,
      fontColorHex: ExcelColor.fromHexString('#FFFFFF'),
      backgroundColorHex: ExcelColor.fromHexString('#1E3A5F'),
      horizontalAlign: HorizontalAlign.Center,
      verticalAlign: VerticalAlign.Center,
    );
    final sectionStyle = CellStyle(
      bold: true,
      fontColorHex: ExcelColor.fromHexString('#1E3A5F'),
      backgroundColorHex: ExcelColor.fromHexString('#E8EEF5'),
    );
    final editableStyle = CellStyle(
      bold: true,
      backgroundColorHex: ExcelColor.fromHexString('#FFF9C4'),
      horizontalAlign: HorizontalAlign.Right,
    );
    final totalStyle = CellStyle(
      bold: true,
      backgroundColorHex: ExcelColor.fromHexString('#F1F5F9'),
    );

    // ------------------------------------------------------------------
    // Sheet 1: Rebalance Planner
    // ------------------------------------------------------------------
    final s1 = excel['Rebalance Planner'];
    final itemCount = snapshot.items.length;
    final firstDataRow = 7; // 1-indexed Excel row
    final lastDataRow = itemCount > 0 ? firstDataRow + itemCount - 1 : firstDataRow;
    final totalRow = itemCount > 0 ? lastDataRow + 1 : firstDataRow;

    s1.updateCell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0), TextCellValue(isThai ? 'ตารางวางแผนจัดพอร์ตและ Rebalance' : 'Portfolio Rebalance Planner'));
    s1.updateCell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: 0), TextCellValue(dateFmt.format(snapshot.generatedAt)));
    s1.updateCell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 1), TextCellValue(isThai ? 'ขอบเขตข้อมูล' : 'Scope'));
    s1.updateCell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: 1), TextCellValue(snapshot.scopeLabel));
    s1.updateCell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: 1), TextCellValue(isThai ? 'รวมเงินสด (Cash)' : 'Include Cash'));
    s1.updateCell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: 1), TextCellValue(snapshot.includeCash ? (isThai ? 'รวม' : 'Yes') : (isThai ? 'ไม่รวม' : 'No')));

    s1.updateCell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 2), TextCellValue(isThai ? 'มูลค่าพอร์ตปัจจุบันรวม (บาท)' : 'Current Total Value (THB)'));
    s1.updateCell(
      CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: 2),
      itemCount > 0 ? FormulaCellValue('SUM(G$firstDataRow:G$lastDataRow)') : const DoubleCellValue(0.0),
      cellStyle: totalStyle,
    );

    s1.updateCell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 3), TextCellValue(isThai ? 'เงินลงทุนเพิ่มใหม่ (บาท) [กรอกช่องสีเหลือง]' : 'New Cash to Invest (THB) [Editable]'));
    s1.updateCell(
      CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: 3),
      const DoubleCellValue(0.0),
      cellStyle: editableStyle,
    );

    s1.updateCell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 4), TextCellValue(isThai ? 'มูลค่าพอร์ตรวมหลังเติมเงิน (บาท)' : 'Projected Total After New Cash (THB)'));
    s1.updateCell(
      CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: 4),
      const FormulaCellValue('B3+B4'),
      cellStyle: totalStyle,
    );

    final s1Headers = isThai
        ? [
            'สัญลักษณ์',
            'ชื่อสินทรัพย์',
            'ประเภทสินทรัพย์',
            'พอร์ตย่อย',
            'สกุลเงิน',
            'ราคาล่าสุด (บาท)',
            'มูลค่าปัจจุบัน (บาท)',
            'สัดส่วนปัจจุบัน (%)',
            'เป้าหมาย (%) [กรอกแก้ได้]',
            'มูลค่าเป้าหมาย (บาท)',
            'ซื้อเพิ่ม / ขายออก (บาท)',
            'จำนวนหน่วยโดยประมาณ',
            'คำแนะนำ',
          ]
        : [
            'Symbol',
            'Asset Name',
            'Asset Class',
            'Sub-Portfolio',
            'Currency',
            'Current Price (THB)',
            'Current Value (THB)',
            'Current Weight (%)',
            'Target Weight (%) [Editable]',
            'Target Value (THB)',
            'Buy / Sell (THB)',
            'Est. Units (+/-)',
            'Action',
          ];

    for (var c = 0; c < s1Headers.length; c++) {
      s1.updateCell(
        CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 5),
        TextCellValue(s1Headers[c]),
        cellStyle: headerStyle,
      );
    }

    for (var i = 0; i < itemCount; i++) {
      final item = snapshot.items[i];
      final r = firstDataRow + i; // 1-indexed Excel formula row
      final rIdx = r - 1; // 0-indexed sheet row

      final priceThb = item.isCash ? 1.0 : item.currentPriceThbSatang / 100.0;
      final valueThb = item.currentValueThbSatang / 100.0;
      final targetPctDefault = double.parse(item.weightPercent.toStringAsFixed(2));

      s1.updateCell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: rIdx), TextCellValue(item.symbol));
      s1.updateCell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: rIdx), TextCellValue(item.name));
      s1.updateCell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: rIdx), TextCellValue(item.assetClassLabel));
      s1.updateCell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: rIdx), TextCellValue(item.subPortfolioName));
      s1.updateCell(CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: rIdx), TextCellValue(item.currencyCode));
      s1.updateCell(CellIndex.indexByColumnRow(columnIndex: 5, rowIndex: rIdx), DoubleCellValue(priceThb));
      s1.updateCell(CellIndex.indexByColumnRow(columnIndex: 6, rowIndex: rIdx), DoubleCellValue(valueThb));
      s1.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 7, rowIndex: rIdx),
        FormulaCellValue('IF(\$G\$$totalRow>0,G$r/\$G\$$totalRow*100,0)'),
      );
      s1.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 8, rowIndex: rIdx),
        DoubleCellValue(targetPctDefault),
        cellStyle: editableStyle,
      );
      s1.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 9, rowIndex: rIdx),
        FormulaCellValue('\$B\$5*I$r/100'),
      );
      s1.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 10, rowIndex: rIdx),
        FormulaCellValue('J$r-G$r'),
      );
      s1.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 11, rowIndex: rIdx),
        FormulaCellValue('IF(F$r>0,K$r/F$r,0)'),
      );
      s1.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 12, rowIndex: rIdx),
        FormulaCellValue(
          isThai
              ? 'IF(ABS(K$r)<100,"พอดีแล้ว",IF(K$r>0,"ซื้อเพิ่ม","ขายลดสัดส่วน"))'
              : 'IF(ABS(K$r)<100,"On Target",IF(K$r>0,"Buy","Trim / Sell"))',
        ),
      );
    }

    if (itemCount > 0) {
      final tIdx = totalRow - 1;
      s1.updateCell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: tIdx), TextCellValue(isThai ? 'รวมทั้งหมด' : 'TOTAL'), cellStyle: totalStyle);
      s1.updateCell(CellIndex.indexByColumnRow(columnIndex: 6, rowIndex: tIdx), FormulaCellValue('SUM(G$firstDataRow:G$lastDataRow)'), cellStyle: totalStyle);
      s1.updateCell(CellIndex.indexByColumnRow(columnIndex: 7, rowIndex: tIdx), FormulaCellValue('SUM(H$firstDataRow:H$lastDataRow)'), cellStyle: totalStyle);
      s1.updateCell(CellIndex.indexByColumnRow(columnIndex: 8, rowIndex: tIdx), FormulaCellValue('SUM(I$firstDataRow:I$lastDataRow)'), cellStyle: totalStyle);
      s1.updateCell(CellIndex.indexByColumnRow(columnIndex: 9, rowIndex: tIdx), FormulaCellValue('SUM(J$firstDataRow:J$lastDataRow)'), cellStyle: totalStyle);
      s1.updateCell(CellIndex.indexByColumnRow(columnIndex: 10, rowIndex: tIdx), FormulaCellValue('SUM(K$firstDataRow:K$lastDataRow)'), cellStyle: totalStyle);
      s1.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 12, rowIndex: tIdx),
        FormulaCellValue(
          isThai
              ? 'IF(ABS(I$totalRow-100)>0.05,"ตรวจสอบ: เป้าหมายรวมต้องเท่ากับ 100%","เป้าหมายครบ 100%")'
              : 'IF(ABS(I$totalRow-100)>0.05,"Check: Target % must equal 100%","Target OK (100%)")',
        ),
        cellStyle: totalStyle,
      );
    }

    final s1Widths = [16.0, 28.0, 20.0, 18.0, 10.0, 16.0, 18.0, 16.0, 18.0, 18.0, 18.0, 16.0, 26.0];
    for (var c = 0; c < s1Widths.length; c++) {
      s1.setColumnWidth(c, s1Widths[c]);
    }

    // ------------------------------------------------------------------
    // Sheet 2: Allocation Summary
    // ------------------------------------------------------------------
    final s2 = excel['Allocation Summary'];
    var r2 = 0;
    s2.updateCell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: r2), TextCellValue(isThai ? 'สรุปสัดส่วนสินทรัพย์ (Allocation Summary)' : 'Allocation Summary'), cellStyle: sectionStyle);
    s2.updateCell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: r2), TextCellValue(dateFmt.format(snapshot.generatedAt)));
    r2 += 2;

    // Section 1: By Asset Class
    s2.updateCell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: r2++), TextCellValue(isThai ? '1. สัดส่วนตามประเภทสินทรัพย์ (Asset Class)' : '1. Allocation by Asset Class'), cellStyle: sectionStyle);
    final classHeaders = isThai ? ['ประเภทสินทรัพย์', 'จำนวนรายการ', 'มูลค่า (บาท)', 'สัดส่วน (%)'] : ['Asset Class', 'Items', 'Value (THB)', 'Weight (%)'];
    for (var c = 0; c < classHeaders.length; c++) {
      s2.updateCell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r2), TextCellValue(classHeaders[c]), cellStyle: headerStyle);
    }
    r2++;
    for (final g in snapshot.byAssetClass) {
      s2.updateCell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: r2), TextCellValue(g.label));
      s2.updateCell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: r2), IntCellValue(g.itemCount));
      s2.updateCell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: r2), DoubleCellValue(g.valueThbSatang / 100.0));
      s2.updateCell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: r2), DoubleCellValue(double.parse(g.weightPercent.toStringAsFixed(2))));
      r2++;
    }
    r2++;

    // Section 2: By Currency
    s2.updateCell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: r2++), TextCellValue(isThai ? '2. สัดส่วนตามสกุลเงิน (Currency Exposure)' : '2. Exposure by Currency'), cellStyle: sectionStyle);
    final ccyHeaders = isThai ? ['สกุลเงิน', 'จำนวนรายการ', 'มูลค่า (บาท)', 'สัดส่วน (%)'] : ['Currency', 'Items', 'Value (THB)', 'Weight (%)'];
    for (var c = 0; c < ccyHeaders.length; c++) {
      s2.updateCell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r2), TextCellValue(ccyHeaders[c]), cellStyle: headerStyle);
    }
    r2++;
    for (final g in snapshot.byCurrency) {
      s2.updateCell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: r2), TextCellValue(g.label));
      s2.updateCell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: r2), IntCellValue(g.itemCount));
      s2.updateCell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: r2), DoubleCellValue(g.valueThbSatang / 100.0));
      s2.updateCell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: r2), DoubleCellValue(double.parse(g.weightPercent.toStringAsFixed(2))));
      r2++;
    }
    r2++;

    // Section 3: By Sub-Portfolio
    s2.updateCell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: r2++), TextCellValue(isThai ? '3. สัดส่วนตามพอร์ตย่อย (Sub-Portfolio)' : '3. Allocation by Sub-Portfolio'), cellStyle: sectionStyle);
    final spHeaders = isThai ? ['พอร์ตย่อย', 'จำนวนรายการ', 'มูลค่า (บาท)', 'สัดส่วน (%)'] : ['Sub-Portfolio', 'Items', 'Value (THB)', 'Weight (%)'];
    for (var c = 0; c < spHeaders.length; c++) {
      s2.updateCell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r2), TextCellValue(spHeaders[c]), cellStyle: headerStyle);
    }
    r2++;
    for (final g in snapshot.bySubPortfolio) {
      s2.updateCell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: r2), TextCellValue(g.label));
      s2.updateCell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: r2), IntCellValue(g.itemCount));
      s2.updateCell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: r2), DoubleCellValue(g.valueThbSatang / 100.0));
      s2.updateCell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: r2), DoubleCellValue(double.parse(g.weightPercent.toStringAsFixed(2))));
      r2++;
    }

    // Section 4: Cash Breakdown (only when cash buckets exist)
    if (snapshot.cashBuckets.isNotEmpty) {
      r2++;
      s2.updateCell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: r2++), TextCellValue(isThai ? '4. รายละเอียดกลุ่มเงินสด (ไม่แสดงเลขบัญชี)' : '4. Cash Breakdown (Privacy-safe)'), cellStyle: sectionStyle);
      final cashHeaders = isThai
          ? ['รหัส', 'ประเภทเงินสด', 'สกุลเงิน', 'ยอดสกุลเดิม', 'เรต FX', 'มูลค่า (บาท)', 'สัดส่วน (%)']
          : ['Code', 'Cash Bucket', 'Currency', 'Native Amount', 'FX Rate', 'Value (THB)', 'Weight (%)'];
      for (var c = 0; c < cashHeaders.length; c++) {
        s2.updateCell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r2), TextCellValue(cashHeaders[c]), cellStyle: headerStyle);
      }
      r2++;
      for (final b in snapshot.cashBuckets) {
        final wt = snapshot.totalValueThbSatang > 0
            ? (b.thbValueSatang / snapshot.totalValueThbSatang) * 100.0
            : 0.0;
        s2.updateCell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: r2), TextCellValue(b.code));
        s2.updateCell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: r2), TextCellValue(b.label(isThai)));
        s2.updateCell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: r2), TextCellValue(b.currencyCode));
        s2.updateCell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: r2), DoubleCellValue(b.nativeBalanceSatang / 100.0));
        s2.updateCell(CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: r2), DoubleCellValue(double.tryParse(b.fxRate.toString()) ?? 1.0));
        s2.updateCell(CellIndex.indexByColumnRow(columnIndex: 5, rowIndex: r2), DoubleCellValue(b.thbValueSatang / 100.0));
        s2.updateCell(CellIndex.indexByColumnRow(columnIndex: 6, rowIndex: r2), DoubleCellValue(double.parse(wt.toStringAsFixed(2))));
        r2++;
      }
    }

    final s2Widths = [24.0, 28.0, 14.0, 16.0, 12.0, 16.0, 14.0];
    for (var c = 0; c < s2Widths.length; c++) {
      s2.setColumnWidth(c, s2Widths[c]);
    }

    // ------------------------------------------------------------------
    // Sheet 3: Holdings Detail
    // ------------------------------------------------------------------
    final s3 = excel['Holdings Detail'];
    final s3Headers = isThai
        ? [
            'สัญลักษณ์',
            'ชื่อสินทรัพย์',
            'ประเภท',
            'ตลาด',
            'พอร์ตย่อย',
            'สกุลเงิน',
            'จำนวนหน่วย',
            'ต้นทุนเฉลี่ย (สกุลเดิม)',
            'ต้นทุนเฉลี่ย (บาท)',
            'ราคาล่าสุด (สกุลเดิม)',
            'ราคาล่าสุด (บาท)',
            'เรต FX',
            'ต้นทุนรวม (บาท)',
            'มูลค่าตลาด (บาท)',
            'สัดส่วน (%)',
            'กำไรจากราคา (บาท)',
            'กำไรจากค่าเงิน (บาท)',
            'กำไร/ขาดทุนรวม (บาท)',
            'ผลตอบแทน (%)',
            'วันที่อัปเดตราคา',
          ]
        : [
            'Symbol',
            'Name',
            'Asset Class',
            'Market',
            'Sub-Portfolio',
            'Currency',
            'Units',
            'Avg Cost (Orig)',
            'Avg Cost (THB)',
            'Current Price (Orig)',
            'Current Price (THB)',
            'FX Rate',
            'Total Cost (THB)',
            'Market Value (THB)',
            'Weight (%)',
            'Price P&L (THB)',
            'FX P&L (THB)',
            'Total P&L (THB)',
            'Return (%)',
            'Price Updated Date',
          ];

    for (var c = 0; c < s3Headers.length; c++) {
      s3.updateCell(
        CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 0),
        TextCellValue(s3Headers[c]),
        cellStyle: headerStyle,
      );
    }

    for (var i = 0; i < snapshot.items.length; i++) {
      final item = snapshot.items[i];
      final rIdx = i + 1;
      s3.updateCell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: rIdx), TextCellValue(item.symbol));
      s3.updateCell(CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: rIdx), TextCellValue(item.name));
      s3.updateCell(CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: rIdx), TextCellValue(item.assetClassLabel));
      s3.updateCell(CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: rIdx), TextCellValue(item.market ?? ''));
      s3.updateCell(CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: rIdx), TextCellValue(item.subPortfolioName));
      s3.updateCell(CellIndex.indexByColumnRow(columnIndex: 5, rowIndex: rIdx), TextCellValue(item.currencyCode));
      s3.updateCell(CellIndex.indexByColumnRow(columnIndex: 6, rowIndex: rIdx), TextCellValue(item.quantity.toString()));
      s3.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 7, rowIndex: rIdx),
        item.avgCostOrig != null
            ? DoubleCellValue(double.tryParse(item.avgCostOrig!.toString()) ?? 0.0)
            : TextCellValue(''),
      );
      s3.updateCell(CellIndex.indexByColumnRow(columnIndex: 8, rowIndex: rIdx), DoubleCellValue(item.avgCostThbSatang / 100.0));
      s3.updateCell(CellIndex.indexByColumnRow(columnIndex: 9, rowIndex: rIdx), DoubleCellValue(double.tryParse(item.currentPriceOrig.toString()) ?? 0.0));
      s3.updateCell(CellIndex.indexByColumnRow(columnIndex: 10, rowIndex: rIdx), DoubleCellValue(item.currentPriceThbSatang / 100.0));
      s3.updateCell(CellIndex.indexByColumnRow(columnIndex: 11, rowIndex: rIdx), DoubleCellValue(double.tryParse(item.fxRate.toString()) ?? 1.0));
      s3.updateCell(CellIndex.indexByColumnRow(columnIndex: 12, rowIndex: rIdx), DoubleCellValue(item.totalCostThbSatang / 100.0));
      s3.updateCell(CellIndex.indexByColumnRow(columnIndex: 13, rowIndex: rIdx), DoubleCellValue(item.currentValueThbSatang / 100.0));
      s3.updateCell(CellIndex.indexByColumnRow(columnIndex: 14, rowIndex: rIdx), DoubleCellValue(double.parse(item.weightPercent.toStringAsFixed(2))));
      s3.updateCell(CellIndex.indexByColumnRow(columnIndex: 15, rowIndex: rIdx), DoubleCellValue(item.unrealizedPricePnlSatang / 100.0));
      s3.updateCell(CellIndex.indexByColumnRow(columnIndex: 16, rowIndex: rIdx), DoubleCellValue(item.unrealizedFxPnlSatang / 100.0));
      s3.updateCell(CellIndex.indexByColumnRow(columnIndex: 17, rowIndex: rIdx), DoubleCellValue(item.totalUnrealizedPnlSatang / 100.0));
      s3.updateCell(CellIndex.indexByColumnRow(columnIndex: 18, rowIndex: rIdx), DoubleCellValue(double.parse(item.returnPercent.toStringAsFixed(2))));
      s3.updateCell(
        CellIndex.indexByColumnRow(columnIndex: 19, rowIndex: rIdx),
        TextCellValue(item.lastPriceDate != null ? dayFmt.format(item.lastPriceDate!.toLocal()) : ''),
      );
    }

    final s3Widths = [14.0, 26.0, 18.0, 12.0, 16.0, 10.0, 16.0, 16.0, 16.0, 16.0, 16.0, 10.0, 16.0, 16.0, 12.0, 16.0, 16.0, 16.0, 12.0, 16.0];
    for (var c = 0; c < s3Widths.length; c++) {
      s3.setColumnWidth(c, s3Widths[c]);
    }

    if (excel.tables.containsKey(defaultSheet)) {
      excel.delete(defaultSheet);
    }
    excel.setDefaultSheet('Rebalance Planner');

    final encoded = excel.save();
    return Uint8List.fromList(encoded ?? const <int>[]);
  }

  /// Generates a privacy-safe Markdown summary ready to paste into AI tools for rebalancing.
  static String buildAiPromptMarkdown(
    PortfolioRebalanceSnapshot snapshot, {
    required bool isThai,
  }) {
    final buf = StringBuffer();
    final moneyFmt = NumberFormat('#,##0.00');
    final dateFmt = DateFormat('yyyy-MM-dd HH:mm');
    String thb(int satang) => '฿${moneyFmt.format(satang / 100.0)}';
    String pct(double v) => '${v.toStringAsFixed(2)}%';

    final cashPct = snapshot.totalValueThbSatang > 0
        ? (snapshot.cashValueThbSatang / snapshot.totalValueThbSatang) * 100.0
        : 0.0;
    final investedPct = snapshot.totalValueThbSatang > 0
        ? (snapshot.investedValueThbSatang / snapshot.totalValueThbSatang) * 100.0
        : 0.0;
    final totalRetPct = snapshot.investedCostThbSatang > 0
        ? (snapshot.totalUnrealizedPnlSatang / snapshot.investedCostThbSatang) * 100.0
        : 0.0;

    if (isThai) {
      buf.writeln('# สรุปพอร์ตการลงทุนเพื่อวางแผนจัดพอร์ต & Rebalance');
      buf.writeln('- ข้อมูล ณ วันที่: ${dateFmt.format(snapshot.generatedAt)}');
      buf.writeln('- ขอบเขต: ${snapshot.scopeLabel}');
      buf.writeln('- รวมเงินสด (Cash/FCD/Offshore): ${snapshot.includeCash ? "รวม" : "ไม่รวม"}');
      buf.writeln('');
      buf.writeln('## ภาพรวมพอร์ต');
      buf.writeln('- มูลค่ารวมทั้งหมด: ${thb(snapshot.totalValueThbSatang)}');
      buf.writeln('- สินทรัพย์ลงทุน: ${thb(snapshot.investedValueThbSatang)} (${pct(investedPct)})');
      if (snapshot.includeCash) {
        buf.writeln('- เงินสด / สภาพคล่อง: ${thb(snapshot.cashValueThbSatang)} (${pct(cashPct)})');
      }
      buf.writeln('- ต้นทุนรวมพอร์ตลงทุน: ${thb(snapshot.investedCostThbSatang)}');
      buf.writeln('- กำไร/ขาดทุนที่ยังไม่เกิดขึ้น: ${thb(snapshot.totalUnrealizedPnlSatang)} (${pct(totalRetPct)})');
      buf.writeln('  - กำไร/ขาดทุนจากราคา (Price P&L): ${thb(snapshot.totalUnrealizedPricePnlSatang)}');
      buf.writeln('  - กำไร/ขาดทุนจากค่าเงิน (FX P&L): ${thb(snapshot.totalUnrealizedFxPnlSatang)}');
      if (snapshot.stalePriceAssetCount > 0) {
        buf.writeln('- หมายเหตุ: มี ${snapshot.stalePriceAssetCount} สินทรัพย์ที่ราคายังไม่อัปเดตเกิน 7 วัน');
      }
      buf.writeln('');
      buf.writeln('## สัดส่วนตามประเภทสินทรัพย์');
      buf.writeln('| ประเภทสินทรัพย์ | จำนวน | มูลค่า (THB) | สัดส่วน |');
      buf.writeln('|---|---:|---:|---:|');
      for (final g in snapshot.byAssetClass) {
        buf.writeln('| ${g.label} | ${g.itemCount} | ${thb(g.valueThbSatang)} | ${pct(g.weightPercent)} |');
      }
      buf.writeln('');
      buf.writeln('## สัดส่วนตามสกุลเงิน');
      buf.writeln('| สกุลเงิน | มูลค่า (THB) | สัดส่วน |');
      buf.writeln('|---|---:|---:|');
      for (final g in snapshot.byCurrency) {
        buf.writeln('| ${g.label} | ${thb(g.valueThbSatang)} | ${pct(g.weightPercent)} |');
      }
      buf.writeln('');
      buf.writeln('## สัดส่วนตามพอร์ตย่อย');
      buf.writeln('| พอร์ตย่อย | จำนวน | มูลค่า (THB) | สัดส่วน |');
      buf.writeln('|---|---:|---:|---:|');
      for (final g in snapshot.bySubPortfolio) {
        buf.writeln('| ${g.label} | ${g.itemCount} | ${thb(g.valueThbSatang)} | ${pct(g.weightPercent)} |');
      }
      buf.writeln('');
      buf.writeln('## รายการสินทรัพย์ทั้งหมด');
      buf.writeln('| สัญลักษณ์ | ประเภท | พอร์ตย่อย | สกุลเงิน | มูลค่า (THB) | สัดส่วน | Price P&L | FX P&L | ผลตอบแทน |');
      buf.writeln('|---|---|---|---|---:|---:|---:|---:|---:|');
      for (final item in snapshot.items) {
        buf.writeln('| ${item.symbol} | ${item.assetClassLabel} | ${item.subPortfolioName} | ${item.currencyCode} | ${thb(item.currentValueThbSatang)} | ${pct(item.weightPercent)} | ${thb(item.unrealizedPricePnlSatang)} | ${thb(item.unrealizedFxPnlSatang)} | ${pct(item.returnPercent)} |');
      }
      buf.writeln('');
      buf.writeln('---');
      buf.writeln('ช่วยวิเคราะห์การกระจายความเสี่ยง ความกระจุกตัวของสินทรัพย์/สกุลเงิน และเสนอแผน Rebalance จากข้อมูลด้านบน โดยระบุว่าควรเพิ่มหรือลดสัดส่วนตัวไหนบ้างครับ');
    } else {
      buf.writeln('# Portfolio Allocation & Rebalance Summary');
      buf.writeln('- As of: ${dateFmt.format(snapshot.generatedAt)}');
      buf.writeln('- Scope: ${snapshot.scopeLabel}');
      buf.writeln('- Include Cash (THB/FCD/Offshore): ${snapshot.includeCash ? "Yes" : "No"}');
      buf.writeln('');
      buf.writeln('## Overview');
      buf.writeln('- Total Value: ${thb(snapshot.totalValueThbSatang)}');
      buf.writeln('- Invested Assets: ${thb(snapshot.investedValueThbSatang)} (${pct(investedPct)})');
      if (snapshot.includeCash) {
        buf.writeln('- Cash & Liquidity: ${thb(snapshot.cashValueThbSatang)} (${pct(cashPct)})');
      }
      buf.writeln('- Total Cost Basis: ${thb(snapshot.investedCostThbSatang)}');
      buf.writeln('- Unrealized P&L: ${thb(snapshot.totalUnrealizedPnlSatang)} (${pct(totalRetPct)})');
      buf.writeln('  - Price P&L: ${thb(snapshot.totalUnrealizedPricePnlSatang)}');
      buf.writeln('  - FX P&L: ${thb(snapshot.totalUnrealizedFxPnlSatang)}');
      if (snapshot.stalePriceAssetCount > 0) {
        buf.writeln('- Note: ${snapshot.stalePriceAssetCount} assets have prices older than 7 days');
      }
      buf.writeln('');
      buf.writeln('## Allocation by Asset Class');
      buf.writeln('| Asset Class | Items | Value (THB) | Weight |');
      buf.writeln('|---|---:|---:|---:|');
      for (final g in snapshot.byAssetClass) {
        buf.writeln('| ${g.label} | ${g.itemCount} | ${thb(g.valueThbSatang)} | ${pct(g.weightPercent)} |');
      }
      buf.writeln('');
      buf.writeln('## Exposure by Currency');
      buf.writeln('| Currency | Value (THB) | Weight |');
      buf.writeln('|---|---:|---:|');
      for (final g in snapshot.byCurrency) {
        buf.writeln('| ${g.label} | ${thb(g.valueThbSatang)} | ${pct(g.weightPercent)} |');
      }
      buf.writeln('');
      buf.writeln('## Allocation by Sub-Portfolio');
      buf.writeln('| Sub-Portfolio | Items | Value (THB) | Weight |');
      buf.writeln('|---|---:|---:|---:|');
      for (final g in snapshot.bySubPortfolio) {
        buf.writeln('| ${g.label} | ${g.itemCount} | ${thb(g.valueThbSatang)} | ${pct(g.weightPercent)} |');
      }
      buf.writeln('');
      buf.writeln('## Holdings & Cash Detail');
      buf.writeln('| Symbol | Class | Sub-Portfolio | CCY | Value (THB) | Weight | Price P&L | FX P&L | Return |');
      buf.writeln('|---|---|---|---|---:|---:|---:|---:|---:|');
      for (final item in snapshot.items) {
        buf.writeln('| ${item.symbol} | ${item.assetClassLabel} | ${item.subPortfolioName} | ${item.currencyCode} | ${thb(item.currentValueThbSatang)} | ${pct(item.weightPercent)} | ${thb(item.unrealizedPricePnlSatang)} | ${thb(item.unrealizedFxPnlSatang)} | ${pct(item.returnPercent)} |');
      }
      buf.writeln('');
      buf.writeln('---');
      buf.writeln('Please analyze diversification, asset/currency concentration, and suggest a practical rebalancing plan based on the portfolio data above.');
    }

    return buf.toString();
  }

  static String buildFileName(DateTime now) {
    final stamp = DateFormat('yyyyMMdd_HHmm').format(now);
    return 'ours_portfolio_rebalance_$stamp.xlsx';
  }

  static Future<String?> saveOrShareExcel({
    required Uint8List bytes,
    required String fileName,
    required bool isThai,
  }) async {
    if (kIsWeb) {
      downloadFileWeb(bytes, fileName);
      return fileName;
    }

    if (Platform.isWindows) {
      final destPath = await FilePicker.platform.saveFile(
        dialogTitle: isThai ? 'เลือกตำแหน่งบันทึกไฟล์ Excel' : 'Save Excel Rebalance File',
        fileName: fileName,
        type: FileType.custom,
        allowedExtensions: ['xlsx'],
      );
      if (destPath == null || destPath.isEmpty) return null;
      final outPath = destPath.toLowerCase().endsWith('.xlsx') ? destPath : '$destPath.xlsx';
      final file = File(outPath);
      await file.writeAsBytes(bytes, flush: true);
      return file.path;
    }

    final tempDir = await getTemporaryDirectory();
    final file = File(p.join(tempDir.path, fileName));
    await file.writeAsBytes(bytes, flush: true);
    await Share.shareXFiles(
      [
        XFile(
          file.path,
          mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          name: fileName,
        ),
      ],
      text: isThai ? 'สรุปพอร์ตและตาราง Rebalance' : 'Portfolio Allocation & Rebalance Planner',
    );
    return file.path;
  }
}
