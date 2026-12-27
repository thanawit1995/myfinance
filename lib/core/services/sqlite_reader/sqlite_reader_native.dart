import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;
import 'sqlite_backup_data.dart';

int _nativeTempSeq = 0;
final _nativeTempRand = Random();

String _nextTempFileName(String prefix) {
  _nativeTempSeq = (_nativeTempSeq + 1) & 0xFFFF;
  return '${prefix}_${DateTime.now().microsecondsSinceEpoch}_${_nativeTempSeq}_${_nativeTempRand.nextInt(100000)}.db';
}

Future<SqliteBackupData> readSqliteBackupData(Uint8List sqliteBytes) async {
  Directory tempDir;
  try {
    tempDir = await getTemporaryDirectory();
  } catch (_) {
    tempDir = Directory.systemTemp;
  }
  final tempFile = File(p.join(tempDir.path, _nextTempFileName('backup_restore_temp')));
  await tempFile.writeAsBytes(sqliteBytes);

  final db = sqlite.sqlite3.open(tempFile.path, mode: sqlite.OpenMode.readOnly);

  List<Map<String, dynamic>> readTable(String tableName) {
    try {
      final result = db.select('SELECT * FROM "$tableName"');
      return result.map((row) {
        return <String, dynamic>{
          for (final col in result.columnNames) col: row[col],
        };
      }).toList();
    } catch (_) {
      return [];
    }
  }

  // Read all tables once dynamically from SQLite database
  final allTables = <String, List<Map<String, dynamic>>>{};
  try {
    final tableList = db.select(
      "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'android_%'",
    );
    for (final r in tableList) {
      final tName = r['name'] as String;
      allTables[tName] = readTable(tName);
    }
  } catch (_) {}

  final accounts = allTables['accounts'] ?? const <Map<String, dynamic>>[];
  final categories = allTables['categories'] ?? const <Map<String, dynamic>>[];
  final transactions = allTables['transactions'] ?? const <Map<String, dynamic>>[];
  final investmentPortfolios = allTables['investment_portfolios'] ?? const <Map<String, dynamic>>[];
  final assets = allTables['assets'] ?? const <Map<String, dynamic>>[];
  final insurance = allTables['insurance_policies'] ?? const <Map<String, dynamic>>[];
  final liabilities = allTables['liabilities'] ?? const <Map<String, dynamic>>[];
  final budgets = allTables['budgets'] ?? const <Map<String, dynamic>>[];
  final recurring = allTables['recurring_rules'] ?? const <Map<String, dynamic>>[];
  final projects = allTables['projects'] ?? const <Map<String, dynamic>>[];
  final installments = allTables['credit_card_installments'] ?? const <Map<String, dynamic>>[];
  final lots = allTables['investment_lots'] ?? const <Map<String, dynamic>>[];
  final sales = allTables['investment_sales'] ?? const <Map<String, dynamic>>[];
  final invIncomes = allTables['investment_incomes'] ?? const <Map<String, dynamic>>[];
  final taxDeductions = allTables['tax_deductions'] ?? const <Map<String, dynamic>>[];

  DateTime? latestDate;
  try {
    final maxDateRow = db.select('SELECT max(transaction_date) as m_date FROM transactions WHERE deleted_at IS NULL');
    final mVal = maxDateRow.first['m_date'];
    if (mVal is String && mVal.isNotEmpty) {
      latestDate = DateTime.tryParse(mVal)?.toLocal();
    } else if (mVal is int) {
      latestDate = (mVal > 100000000000
          ? DateTime.fromMillisecondsSinceEpoch(mVal, isUtc: true)
          : DateTime.fromMillisecondsSinceEpoch(mVal * 1000, isUtc: true)).toLocal();
    }
  } catch (_) {}

  db.dispose();
  try {
    await tempFile.delete();
  } catch (_) {}

  return SqliteBackupData(
    accountsCount: accounts.where((a) => a['deleted_at'] == null).length,
    transactionsCount: transactions.where((t) => t['deleted_at'] == null).length,
    latestTransactionDate: latestDate,
    accounts: accounts,
    categories: categories,
    transactions: transactions,
    investmentPortfolios: investmentPortfolios,
    assets: assets,
    insurancePolicies: insurance,
    liabilities: liabilities,
    budgets: budgets,
    recurringRules: recurring,
    projects: projects,
    creditCardInstallments: installments,
    investmentLots: lots,
    investmentSales: sales,
    investmentIncomes: invIncomes,
    taxDeductions: taxDeductions,
    allTables: allTables,
  );
}

Future<Uint8List> dumpDriftDatabaseToSqliteBytes(dynamic db) async {
  try {
    await db.customStatement('PRAGMA wal_checkpoint(TRUNCATE);');
  } catch (_) {}

  Directory tempDir;
  try {
    tempDir = await getTemporaryDirectory();
  } catch (_) {
    tempDir = Directory.systemTemp;
  }
  final tempFile = File(p.join(tempDir.path, _nextTempFileName('dump_temp')));
  if (await tempFile.exists()) await tempFile.delete();

  final exportDb = sqlite.sqlite3.open(tempFile.path);
  try {
    exportDb.execute('PRAGMA foreign_keys = OFF;');

    final tables = await db.customSelect(
      "SELECT name, sql FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' AND name NOT LIKE '_drift_%' AND sql IS NOT NULL ORDER BY name;",
    ).get();

    for (final t in tables) {
      final tableName = t.data['name'] as String;
      final tableSql = t.data['sql'] as String;
      exportDb.execute(tableSql);

      final rows = await db.customSelect('SELECT * FROM "$tableName";').get();
      if (rows.isEmpty) continue;

      final firstRow = rows.first.data;
      final cols = firstRow.keys.map((c) => '"$c"').join(', ');
      final placeholders = firstRow.keys.map((_) => '?').join(', ');
      final stmt = exportDb.prepare('INSERT INTO "$tableName" ($cols) VALUES ($placeholders);');

      for (final r in rows) {
        final values = firstRow.keys.map((c) => r.data[c]).toList();
        stmt.execute(values);
      }
      stmt.dispose();
    }

    final indices = await db.customSelect(
      "SELECT name, sql FROM sqlite_master WHERE type='index' AND sql IS NOT NULL;",
    ).get();
    for (final idx in indices) {
      final idxSql = idx.data['sql'] as String;
      try {
        exportDb.execute(idxSql);
      } catch (_) {}
    }

    final views = await db.customSelect(
      "SELECT name, sql FROM sqlite_master WHERE type='view' AND sql IS NOT NULL;",
    ).get();
    for (final v in views) {
      final viewSql = v.data['sql'] as String;
      try {
        exportDb.execute(viewSql);
      } catch (_) {}
    }

    try {
      final int ver = (db.schemaVersion is int) ? (db.schemaVersion as int) : 10;
      exportDb.execute('PRAGMA user_version = $ver;');
    } catch (_) {
      exportDb.execute('PRAGMA user_version = 10;');
    }
  } finally {
    exportDb.dispose();
  }

  final bytes = await tempFile.readAsBytes();
  try {
    await tempFile.delete();
  } catch (_) {}
  return bytes;
}

