import 'package:decimal/decimal.dart';
import 'sqlite_reader/sqlite_backup_data.dart';

/// ประเภทของการเปลี่ยนแปลงเมื่อย้อนเวลากลับไปจุดที่เลือกเทียบกับข้อมูลปัจจุบัน
enum TimeMachineChangeKind {
  /// มีอยู่ในอดีต แต่ปัจจุบันหายไป/ถูกลบ -> จะกลับคืนมา
  added,

  /// เพิ่งเกิดขึ้นหลังจุดเวลานั้น -> จะหายไปเมื่อย้อนเวลา
  removed,

  /// มีอยู่ทั้งสองช่วงเวลา แต่ค่าหลักถูกแก้ไข -> จะย้อนกลับเป็นค่าเดิม
  modified,
}

class TimeMachineSampleChange {
  final String table;
  final TimeMachineChangeKind kind;
  final String title;
  final DateTime? date;
  final int? currentAmountSatang;
  final int? targetAmountSatang;
  final String? detail;

  const TimeMachineSampleChange({
    required this.table,
    required this.kind,
    required this.title,
    this.date,
    this.currentAmountSatang,
    this.targetAmountSatang,
    this.detail,
  });
}

class TimeMachineTableDiff {
  final int willRestoreCount;
  final int willRemoveCount;
  final int willModifyCount;

  const TimeMachineTableDiff({
    required this.willRestoreCount,
    required this.willRemoveCount,
    required this.willModifyCount,
  });

  int get totalChanges => willRestoreCount + willRemoveCount + willModifyCount;
  bool get hasChanges => totalChanges > 0;
}

class TimeMachineDiffReport {
  final TimeMachineTableDiff transactions;
  final TimeMachineTableDiff accounts;
  final TimeMachineTableDiff assets;
  final TimeMachineTableDiff investmentLots;
  final TimeMachineTableDiff budgets;
  final TimeMachineTableDiff liabilities;
  final TimeMachineTableDiff insurancePolicies;
  final List<TimeMachineSampleChange> sampleChanges;

  const TimeMachineDiffReport({
    required this.transactions,
    required this.accounts,
    required this.assets,
    required this.investmentLots,
    required this.budgets,
    required this.liabilities,
    required this.insurancePolicies,
    required this.sampleChanges,
  });

  bool get hasAnyChange =>
      transactions.hasChanges ||
      accounts.hasChanges ||
      assets.hasChanges ||
      investmentLots.hasChanges ||
      budgets.hasChanges ||
      liabilities.hasChanges ||
      insurancePolicies.hasChanges;
}

/// เปรียบเทียบข้อมูลปัจจุบันกับข้อมูลในจุดย้อนเวลา (Time Machine Snapshot)
/// ใช้จำนวนเงินหน่วยสตางค์ (int) และ Decimal เพื่อความแม่นยำ 100%
class TimeMachineDiffCalculator {
  static const int maxSampleChanges = 10;

  static TimeMachineDiffReport compare({
    required SqliteBackupData current,
    required SqliteBackupData target,
  }) {
    final currentAssetsById = _indexActiveRows(
      _rowsFor(current, 'assets', current.assets),
    );
    final targetAssetsById = _indexActiveRows(
      _rowsFor(target, 'assets', target.assets),
    );
    final assetNames = <String, String>{
      for (final e in currentAssetsById.entries)
        e.key: _assetDisplayName(e.value),
      for (final e in targetAssetsById.entries)
        e.key: _assetDisplayName(e.value),
    };

    final currentCatsById = _indexActiveRows(
      _rowsFor(current, 'categories', current.categories),
    );
    final targetCatsById = _indexActiveRows(
      _rowsFor(target, 'categories', target.categories),
    );
    final categoryNames = <String, String>{
      for (final e in currentCatsById.entries)
        e.key: _categoryDisplayName(e.value),
      for (final e in targetCatsById.entries)
        e.key: _categoryDisplayName(e.value),
    };

    final txSamples = <TimeMachineSampleChange>[];
    final txDiff = _diffTable(
      currentRows: _rowsFor(current, 'transactions', current.transactions),
      targetRows: _rowsFor(target, 'transactions', target.transactions),
      keyExtractor: _transactionKeyValues,
      onDifference: (kind, curRow, tgtRow) {
        final primaryRow = tgtRow ?? curRow!;
        final catId = _asString(primaryRow['category_id']);
        final assetId = _asString(primaryRow['asset_id']);
        final note = _asString(primaryRow['note'])?.trim();
        final txType = _asString(primaryRow['transaction_type']) ?? 'expense';
        final fallbackTitle = _txTypeLabel(txType);
        final catLabel = catId != null ? categoryNames[catId] : null;
        final assetLabel = assetId != null ? assetNames[assetId] : null;
        final title = (note != null && note.isNotEmpty)
            ? note
            : (assetLabel ?? catLabel ?? fallbackTitle);

        txSamples.add(
          TimeMachineSampleChange(
            table: 'transactions',
            kind: kind,
            title: title,
            date: _parseDate(primaryRow['transaction_date']),
            currentAmountSatang: curRow == null ? null : _asInt(curRow['amount_thb_satang']),
            targetAmountSatang: tgtRow == null ? null : _asInt(tgtRow['amount_thb_satang']),
            detail: catLabel,
          ),
        );
      },
    );

    final lotSamples = <TimeMachineSampleChange>[];
    final lotsDiff = _diffTable(
      currentRows: _rowsFor(current, 'investment_lots', current.investmentLots),
      targetRows: _rowsFor(target, 'investment_lots', target.investmentLots),
      keyExtractor: _investmentLotKeyValues,
      onDifference: (kind, curRow, tgtRow) {
        final primaryRow = tgtRow ?? curRow!;
        final assetId = _asString(primaryRow['asset_id']);
        final assetLabel = assetId != null ? (assetNames[assetId] ?? 'สินทรัพย์') : 'สินทรัพย์';
        final qtyStr = _formatDecimalStr(_asString(primaryRow['quantity']));

        lotSamples.add(
          TimeMachineSampleChange(
            table: 'investment_lots',
            kind: kind,
            title: '$assetLabel ($qtyStr หน่วย)',
            date: _parseDate(primaryRow['buy_date']),
            currentAmountSatang: curRow == null ? null : _asInt(curRow['total_cost_thb_satang']),
            targetAmountSatang: tgtRow == null ? null : _asInt(tgtRow['total_cost_thb_satang']),
          ),
        );
      },
    );

    final accountsDiff = _diffTable(
      currentRows: _rowsFor(current, 'accounts', current.accounts),
      targetRows: _rowsFor(target, 'accounts', target.accounts),
      keyExtractor: _accountKeyValues,
    );

    final assetsDiff = _diffTable(
      currentRows: _rowsFor(current, 'assets', current.assets),
      targetRows: _rowsFor(target, 'assets', target.assets),
      keyExtractor: _assetKeyValues,
    );

    final budgetsDiff = _diffTable(
      currentRows: _rowsFor(current, 'budgets', current.budgets),
      targetRows: _rowsFor(target, 'budgets', target.budgets),
      keyExtractor: _budgetKeyValues,
    );

    final liabilitiesDiff = _diffTable(
      currentRows: _rowsFor(current, 'liabilities', current.liabilities),
      targetRows: _rowsFor(target, 'liabilities', target.liabilities),
      keyExtractor: _liabilityKeyValues,
    );

    final insuranceDiff = _diffTable(
      currentRows: _rowsFor(current, 'insurance_policies', current.insurancePolicies),
      targetRows: _rowsFor(target, 'insurance_policies', target.insurancePolicies),
      keyExtractor: _insuranceKeyValues,
    );

    // Prioritize transactions & investment lots sorted newest first
    final combinedSamples = <TimeMachineSampleChange>[...txSamples, ...lotSamples];
    combinedSamples.sort((a, b) {
      final ad = a.date;
      final bd = b.date;
      if (ad == null && bd == null) return 0;
      if (ad == null) return 1;
      if (bd == null) return -1;
      return bd.compareTo(ad);
    });

    return TimeMachineDiffReport(
      transactions: txDiff,
      accounts: accountsDiff,
      assets: assetsDiff,
      investmentLots: lotsDiff,
      budgets: budgetsDiff,
      liabilities: liabilitiesDiff,
      insurancePolicies: insuranceDiff,
      sampleChanges: combinedSamples.take(maxSampleChanges).toList(),
    );
  }

  static List<Map<String, dynamic>> _rowsFor(
    SqliteBackupData data,
    String tableName,
    List<Map<String, dynamic>> typedRows,
  ) {
    final fromAll = data.allTables[tableName];
    if (fromAll != null && fromAll.isNotEmpty) return fromAll;
    return typedRows;
  }

  static Map<String, Map<String, dynamic>> _indexActiveRows(List<Map<String, dynamic>> rows) {
    final map = <String, Map<String, dynamic>>{};
    for (final row in rows) {
      if (row['deleted_at'] != null) continue;
      final id = _asString(row['id']);
      if (id == null || id.isEmpty) continue;
      map[id] = row;
    }
    return map;
  }

  static TimeMachineTableDiff _diffTable({
    required List<Map<String, dynamic>> currentRows,
    required List<Map<String, dynamic>> targetRows,
    required List<String> Function(Map<String, dynamic> row) keyExtractor,
    void Function(
      TimeMachineChangeKind kind,
      Map<String, dynamic>? currentRow,
      Map<String, dynamic>? targetRow,
    )? onDifference,
  }) {
    final curMap = _indexActiveRows(currentRows);
    final tgtMap = _indexActiveRows(targetRows);

    int restoreCount = 0;
    int removeCount = 0;
    int modifyCount = 0;

    // Present in past target snapshot, missing/deleted in current -> will be restored
    for (final entry in tgtMap.entries) {
      final curRow = curMap[entry.key];
      if (curRow == null) {
        restoreCount++;
        onDifference?.call(TimeMachineChangeKind.added, null, entry.value);
      } else {
        final a = keyExtractor(curRow);
        final b = keyExtractor(entry.value);
        if (!_listEquals(a, b)) {
          modifyCount++;
          onDifference?.call(TimeMachineChangeKind.modified, curRow, entry.value);
        }
      }
    }

    // Present in current, absent in past target snapshot -> will disappear
    for (final entry in curMap.entries) {
      if (!tgtMap.containsKey(entry.key)) {
        removeCount++;
        onDifference?.call(TimeMachineChangeKind.removed, entry.value, null);
      }
    }

    return TimeMachineTableDiff(
      willRestoreCount: restoreCount,
      willRemoveCount: removeCount,
      willModifyCount: modifyCount,
    );
  }

  static List<String> _transactionKeyValues(Map<String, dynamic> row) => [
        _asString(row['transaction_type']) ?? '',
        '${_asInt(row['amount_thb_satang'])}',
        '${_asInt(row['amount_original_satang'])}',
        _normalizeDateIso(row['transaction_date']),
        (_asString(row['note']) ?? '').trim(),
        _asString(row['category_id']) ?? '',
        _asString(row['source_account_id']) ?? '',
        _asString(row['destination_account_id']) ?? '',
        _asString(row['asset_id']) ?? '',
      ];

  static List<String> _investmentLotKeyValues(Map<String, dynamic> row) => [
        _asString(row['asset_id']) ?? '',
        _normalizeDecimal(row['quantity']),
        _normalizeDecimal(row['remaining_quantity']),
        '${_asInt(row['total_cost_thb_satang'])}',
        '${_asInt(row['remaining_cost_thb_satang'])}',
        _asString(row['status']) ?? '',
      ];

  static List<String> _accountKeyValues(Map<String, dynamic> row) => [
        (_asString(row['name']) ?? '').trim(),
        _asString(row['account_type']) ?? '',
        _asString(row['currency_code']) ?? '',
        _normalizeBool(row['is_active']),
      ];

  static List<String> _assetKeyValues(Map<String, dynamic> row) => [
        (_asString(row['symbol']) ?? '').trim(),
        (_asString(row['name']) ?? '').trim(),
        _asString(row['asset_type']) ?? '',
        _asString(row['portfolio_id']) ?? '',
      ];

  static List<String> _budgetKeyValues(Map<String, dynamic> row) => [
        _asString(row['category_id']) ?? '',
        '${_asInt(row['limit_satang'])}',
        _normalizeBool(row['is_active']),
      ];

  static List<String> _liabilityKeyValues(Map<String, dynamic> row) => [
        (_asString(row['name']) ?? '').trim(),
        '${_asInt(row['remaining_principal_satang'])}',
        '${_asInt(row['monthly_payment_satang'])}',
      ];

  static List<String> _insuranceKeyValues(Map<String, dynamic> row) => [
        (_asString(row['policy_name']) ?? '').trim(),
        '${_asInt(row['annual_premium_satang'])}',
        '${_asInt(row['sum_insured_satang'])}',
      ];

  static bool _listEquals(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static String? _asString(dynamic v) => v?.toString();

  static int _asInt(dynamic v) {
    if (v == null) return 0;
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v.toString()) ?? 0;
  }

  static String _normalizeBool(dynamic v) {
    if (v is bool) return v ? '1' : '0';
    if (v is num) return v != 0 ? '1' : '0';
    final s = v?.toString().toLowerCase() ?? '0';
    return (s == 'true' || s == '1') ? '1' : '0';
  }

  static String _normalizeDecimal(dynamic v) {
    final s = v?.toString().trim() ?? '0';
    final d = Decimal.tryParse(s);
    if (d == null) return s;
    return d.toString();
  }

  static String _formatDecimalStr(String? raw) {
    if (raw == null || raw.isEmpty) return '0';
    final d = Decimal.tryParse(raw.trim());
    if (d == null) return raw;
    return d.toString();
  }

  static DateTime? _parseDate(dynamic v) {
    if (v == null) return null;
    if (v is DateTime) return v.toLocal();
    if (v is int) {
      return (v > 100000000000
              ? DateTime.fromMillisecondsSinceEpoch(v, isUtc: true)
              : DateTime.fromMillisecondsSinceEpoch(v * 1000, isUtc: true))
          .toLocal();
    }
    if (v is String && v.isNotEmpty) {
      return DateTime.tryParse(v)?.toLocal();
    }
    return null;
  }

  static String _normalizeDateIso(dynamic v) {
    final dt = _parseDate(v);
    if (dt == null) return '';
    return '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  static String _assetDisplayName(Map<String, dynamic> row) {
    final sym = (_asString(row['symbol']) ?? '').trim();
    final name = (_asString(row['name']) ?? '').trim();
    if (sym.isNotEmpty) return sym;
    return name.isNotEmpty ? name : 'สินทรัพย์';
  }

  static String _categoryDisplayName(Map<String, dynamic> row) {
    final th = (_asString(row['name_th']) ?? '').trim();
    final en = (_asString(row['name_en']) ?? '').trim();
    if (th.isNotEmpty) return th;
    return en;
  }

  static String _txTypeLabel(String type) {
    switch (type) {
      case 'income':
        return 'รายรับ';
      case 'transfer':
        return 'โอนเงิน';
      case 'investment_buy':
        return 'ซื้อสินทรัพย์';
      case 'investment_sell':
        return 'ขายสินทรัพย์';
      default:
        return 'รายจ่าย';
    }
  }
}
