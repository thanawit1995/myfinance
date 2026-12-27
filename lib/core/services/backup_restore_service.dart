import 'dart:async';
import 'dart:io';
import 'package:drift/drift.dart' show TableUpdateQuery;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'dart:convert';
import 'dart:math';

import '../database/app_database.dart';
import '../database/database_provider.dart';
import 'backup_crypto_helper.dart';
import 'backup_inspect/backup_inspector.dart';
import 'web_db_helper/web_db_helper.dart';
import 'sqlite_reader/sqlite_reader.dart';

export 'backup_inspect/backup_inspector.dart';

class BackupFolderAccessException implements Exception {
  final String reasonCode; // 'cloud_or_readonly' | 'permission_denied'
  final String message;

  const BackupFolderAccessException(this.reasonCode, this.message);

  @override
  String toString() => message;
}

class SafetyBackupItem {
  final String path;
  final String fileName;
  final DateTime createdAt;
  final int sizeBytes;

  const SafetyBackupItem({
    required this.path,
    required this.fileName,
    required this.createdAt,
    required this.sizeBytes,
  });
}

class RollingBackupItem {
  final String path;
  final String fileName;
  final DateTime createdAt;
  final int sizeBytes;
  final int versionOrder; // 1 = latest, 2 = previous, 3 = older

  const RollingBackupItem({
    required this.path,
    required this.fileName,
    required this.createdAt,
    required this.sizeBytes,
    required this.versionOrder,
  });
}

final backupRestoreServiceProvider = Provider<BackupRestoreService>((ref) {
  final db = ref.watch(databaseProvider);
  final service = BackupRestoreService(db: db, enableAutoBackup: true);
  ref.onDispose(() => service.dispose());
  return service;
});

class BackupRestoreService {
  final AppDatabase db;
  StreamSubscription? _txSubscription;
  Timer? _autoBackupDebounceTimer;
  File? _cachedLocalDbFile;

  static const String designatedFolderKey = 'designated_backup_folder';
  static const String _backupMasterKeyName = 'backup_encryption_master_key';
  final FlutterSecureStorage _secureStorage;

  /// Whether this instance currently holds an active auto-backup table listener.
  bool get hasAutoBackupListener => _txSubscription != null;

  BackupRestoreService({
    required this.db,
    FlutterSecureStorage? secureStorage,
    bool enableAutoBackup = false,
  }) : _secureStorage = secureStorage ?? const FlutterSecureStorage() {
    if (enableAutoBackup) {
      _initAutoBackupListener();
    }
  }

  Future<String> getOrCreateMasterBackupKey() async {
    try {
      final existingKey = await _secureStorage.read(key: _backupMasterKeyName);
      if (existingKey != null && existingKey.isNotEmpty) {
        return existingKey;
      }
      final newKey = base64UrlEncode(List<int>.generate(32, (_) => Random.secure().nextInt(256)));
      await _secureStorage.write(key: _backupMasterKeyName, value: newKey);
      return newKey;
    } catch (_) {
      return 'MyFinance_Vault_EncKey_Default';
    }
  }

  void _initAutoBackupListener() {
    if (kIsWeb) return;
    try {
      db.transactionsDao.onLedgerModified = triggerAutoBackup;
      // Listen to Drift table-update notifications instead of SELECT * FROM transactions
      _txSubscription = db.tableUpdates(TableUpdateQuery.onTable(db.transactions)).listen((_) {
        triggerAutoBackup();
      });
    } catch (_) {}
  }

  void dispose() {
    _autoBackupDebounceTimer?.cancel();
    _txSubscription?.cancel();
    _txSubscription = null;
    try {
      if (db.transactionsDao.onLedgerModified == triggerAutoBackup) {
        db.transactionsDao.onLedgerModified = null;
      }
    } catch (_) {}
  }

  /// ค้นหาไฟล์ฐานข้อมูล SQLite ปัจจุบันของแอปในเครื่อง
  Future<File?> getLocalDatabaseFile() async {
    if (kIsWeb) return null;
    if (_cachedLocalDbFile != null && await _cachedLocalDbFile!.exists()) {
      return _cachedLocalDbFile;
    }

    final candidateNames = [
      'myfinance_vault.sqlite',
      'myfinance.sqlite',
      'myfinance_vault.db',
      'myfinance.db',
    ];

    final searchDirs = <Directory>[];
    try {
      searchDirs.add(await getApplicationDocumentsDirectory());
    } catch (_) {}

    try {
      searchDirs.add(await getApplicationSupportDirectory());
    } catch (_) {}

    final extraDirs = <Directory>[];
    for (final d in searchDirs) {
      try {
        final parent = d.parent;
        extraDirs.add(Directory(p.join(parent.path, 'databases')));
        extraDirs.add(Directory(p.join(parent.path, 'app_flutter')));
        extraDirs.add(Directory(p.join(parent.path, 'files')));
      } catch (_) {}
    }
    searchDirs.addAll(extraDirs);

    for (final dir in searchDirs) {
      for (final name in candidateNames) {
        final f = File(p.join(dir.path, name));
        if (await f.exists()) {
          _cachedLocalDbFile = f;
          return f;
        }
      }
    }

    // Default fallback
    try {
      final docDir = await getApplicationDocumentsDirectory();
      return File(p.join(docDir.path, 'myfinance_vault.sqlite'));
    } catch (_) {
      return null;
    }
  }

  /// ตรวจสอบและดึงข้อมูลสรุปจากไฟล์สำรอง (.db) ก่อนกดยืนยันกู้คืน
  Future<BackupInspectionResult> inspectBackupFile(
    String filePath, {
    Uint8List? bytes,
    String? name,
    String? password,
  }) async {
    // 1. ถ้ามีรหัสผ่านส่งมา ให้ลองถอดด้วยรหัสผ่านนั้น
    if (password != null && password.isNotEmpty) {
      return inspectSqliteDatabaseFile(filePath, bytes: bytes, name: name, password: password);
    }

    // 2. ถ้าไม่ได้ส่งรหัสผ่าน ให้ลองถอดด้วย Master Key ประจำเครื่องก่อน (กรณีไฟล์แบ็กอัปในเครื่องตัวเอง)
    final masterKey = await getOrCreateMasterBackupKey();
    final firstTry = await inspectSqliteDatabaseFile(filePath, bytes: bytes, name: name, password: masterKey);
    if (!firstTry.requiresPassword) {
      return firstTry;
    }

    // 3. ถ้า master key ถอดไม่ได้ (เช่น มาจากเครื่องอื่นที่มีรหัสผ่าน) ให้ส่งผลตรวจว่า requiresPassword = true
    return inspectSqliteDatabaseFile(filePath, bytes: bytes, name: name, password: null);
  }

  /// ส่งออกและเปิดแชร์ไฟล์สำรอง (.db) แบบเข้ารหัส AES-256
  /// - บนมือถือ / Webapp บนมือถือ: เปิด Share sheet (บันทึกลง Drive, ส่งเข้า Line, บันทึกลงเครื่อง)
  /// - บน Windows: เปิด FilePicker ให้เลือกที่บันทึก
  /// - บน Web: ถ้าแชร์ไม่ได้ จะดาวน์โหลดไฟล์ .db ลงเบราว์เซอร์อัตโนมัติ
  /// ส่งออกและเปิดแชร์ไฟล์สำรอง (.db)
  /// - หากไม่ระบุรหัสผ่าน: ส่งออกเป็น SQLite ไบนารีมาตรฐาน เปิดบนมือถือ/คอมเครื่องอื่นได้ทันที 100%
  /// - หากระบุรหัสผ่าน: เข้ารหัสระดับ AES-256 (MYFINANCE_ENC_V1)
  Future<String?> exportAndShareBackup({bool isThai = true, String? customPassword}) async {
    final nowStr = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    final exportFileName = 'myfinance_backup_$nowStr.db';
    final trimmedPassword = customPassword != null && customPassword.trim().isNotEmpty ? customPassword.trim() : null;
    final hasPassword = trimmedPassword != null;

    // Flush WAL to make sure database is fully checkpointed to the main file (both Web and Native)
    try {
      await db.customStatement('PRAGMA wal_checkpoint(TRUNCATE);');
    } catch (_) {}

    if (kIsWeb) {
      Uint8List? bytes;
      try {
        bytes = await dumpDriftDatabaseToSqliteBytes(db);
      } catch (e) {
        debugPrint('dumpDriftDatabaseToSqliteBytes error: $e');
      }
      if (bytes == null || bytes.isEmpty) {
        bytes = await exportWebDatabase();
      }
      if (bytes == null || bytes.isEmpty) {
        throw Exception(isThai ? 'ไม่พบข้อมูลในเบราว์เซอร์' : 'No database in browser storage');
      }

      // เข้ารหัสเฉพาะเมื่อผู้ใช้ตั้งรหัสผ่านเอง หากไม่ตั้งรหัสให้ส่งออกเป็น SQLite แท้
      final bytesToExport = trimmedPassword != null
          ? await BackupCryptoHelper.encryptDatabaseAsync(bytes, trimmedPassword)
          : bytes;

      final shareFileName = hasPassword ? 'myfinance_backup_$nowStr.txt' : exportFileName;
      final xFile = XFile.fromData(
        bytesToExport,
        name: shareFileName,
        mimeType: hasPassword ? 'text/plain' : 'application/octet-stream',
      );

      try {
        await Share.shareXFiles(
          [xFile],
          text: isThai ? 'ไฟล์สำรองข้อมูล MyFinance ($nowStr)' : 'MyFinance Backup ($nowStr)',
        );
        return shareFileName;
      } catch (_) {
        downloadFileWeb(bytesToExport, exportFileName);
        return exportFileName;
      }
    }

    final localDb = await getLocalDatabaseFile();
    if (localDb == null || !await localDb.exists()) {
      throw Exception(isThai ? 'ไม่พบไฟล์ฐานข้อมูลในเครื่อง' : 'Local database file not found');
    }

    final rawBytes = await localDb.readAsBytes();
    final bytesToExport = trimmedPassword != null
        ? await BackupCryptoHelper.encryptDatabaseAsync(rawBytes, trimmedPassword)
        : rawBytes;

    if (Platform.isWindows) {
      // Windows Desktop: Save File dialog
      final destinationPath = await FilePicker.platform.saveFile(
        dialogTitle: isThai ? 'เลือกตำแหน่งที่ต้องการบันทึกไฟล์สำรอง' : 'Save Backup File',
        fileName: exportFileName,
        type: FileType.custom,
        allowedExtensions: ['db', 'sqlite'],
      );

      if (destinationPath != null && destinationPath.isNotEmpty) {
        final destFile = File(destinationPath);
        await destFile.writeAsBytes(bytesToExport, flush: true);
        return destFile.path;
      }
      return null;
    } else {
      // Mobile (Android / iOS): Copy encrypted data to temp & Share Sheet
      final tempDir = await getTemporaryDirectory();
      final shareFile = File(p.join(tempDir.path, exportFileName));
      await shareFile.writeAsBytes(bytesToExport, flush: true);

      final xFile = XFile(
        shareFile.path,
        mimeType: 'application/octet-stream',
        name: exportFileName,
      );

      final result = await Share.shareXFiles(
        [xFile],
        text: isThai ? 'ไฟล์สำรองข้อมูล MyFinance ($nowStr)' : 'MyFinance Backup ($nowStr)',
      );

      return result.status == ShareResultStatus.success ? shareFile.path : shareFile.path;
    }
  }

  /// ดาวน์โหลดไฟล์สำรอง (.db) ตรงๆ สู่เครื่อง (สำหรับ Web)
  Future<String?> downloadBackupDirectly({bool isThai = true, String? customPassword}) async {
    final nowStr = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    final exportFileName = 'myfinance_backup_$nowStr.db';
    final trimmedPassword = customPassword != null && customPassword.trim().isNotEmpty ? customPassword.trim() : null;

    // Flush WAL to make sure database is fully checkpointed to the main file (both Web and Native)
    try {
      await db.customStatement('PRAGMA wal_checkpoint(TRUNCATE);');
    } catch (_) {}

    if (kIsWeb) {
      Uint8List? bytes;
      try {
        bytes = await dumpDriftDatabaseToSqliteBytes(db);
      } catch (e) {
        debugPrint('dumpDriftDatabaseToSqliteBytes error: $e');
      }
      if (bytes == null || bytes.isEmpty) {
        bytes = await exportWebDatabase();
      }
      if (bytes == null || bytes.isEmpty) {
        throw Exception(isThai ? 'ไม่พบข้อมูลในเบราว์เซอร์' : 'No database in browser storage');
      }
      final bytesToExport = trimmedPassword != null
          ? await BackupCryptoHelper.encryptDatabaseAsync(bytes, trimmedPassword)
          : bytes;
      downloadFileWeb(bytesToExport, exportFileName);
      return exportFileName;
    } else {
      return exportAndShareBackup(isThai: isThai, customPassword: customPassword);
    }
  }

  /// กู้คืนฐานข้อมูลจากไฟล์ พร้อม Live Drift Table Injection
  Future<bool> restoreDatabase({
    String? filePath,
    Uint8List? bytes,
    String? password,
    bool isThai = true,
  }) async {
    Uint8List? rawBytes = bytes;
    if (rawBytes == null && filePath != null && filePath.isNotEmpty) {
      final sourceFile = File(filePath);
      if (!await sourceFile.exists()) return false;
      rawBytes = await sourceFile.readAsBytes();
    }

    if (rawBytes == null || rawBytes.isEmpty) return false;

    // ถ้าเป็นไฟล์ที่ถูกเข้ารหัส ให้ถอดรหัสก่อนกู้คืน
    Uint8List dbBytesToWrite = rawBytes;
    if (BackupCryptoHelper.isEncrypted(rawBytes)) {
      bool decrypted = false;
      if (password != null && password.isNotEmpty) {
        try {
          dbBytesToWrite = await BackupCryptoHelper.decryptDatabaseAsync(rawBytes, password);
          decrypted = true;
        } catch (_) {}
      }
      if (!decrypted) {
        try {
          final masterKey = await getOrCreateMasterBackupKey();
          dbBytesToWrite = await BackupCryptoHelper.decryptDatabaseAsync(rawBytes, masterKey);
          decrypted = true;
        } catch (_) {}
      }

      if (!decrypted) {
        throw Exception(isThai
            ? 'รหัสผ่านไฟล์สำรองข้อมูลไม่ถูกต้อง หรือไฟล์ถูกล็อกเฉพาะเครื่องเดิม'
            : 'Invalid backup password or file locked to another device');
      }
    }

    // 0. Create Safety Backup BEFORE modifying or overwriting the live database (Native)
    File? localDb;
    if (!kIsWeb) {
      try {
        await db.customStatement('PRAGMA wal_checkpoint(TRUNCATE);');
      } catch (_) {}
      localDb = await getLocalDatabaseFile();
      if (localDb != null && await localDb.exists()) {
        await _createSafetyBackup(localDb);
      }
    }

    // 1. Live Data Injection: นำข้อมูลทุกตารางเข้า Drift Database สดๆ ทันที
    bool liveInjectionSuccess = false;
    try {
      final backupData = await readSqliteBackupData(dbBytesToWrite);
      await _applyBackupDataToDrift(backupData);
      await db.applyV16DataRepairs();
      liveInjectionSuccess = true;
    } catch (e) {
      debugPrint('Live injection note: $e');
    }

    // 2. Persist to storage
    if (kIsWeb) {
      final ok = await restoreWebDatabase(dbBytesToWrite);
      return ok;
    }

    if (liveInjectionSuccess) {
      // ฐานข้อมูล Drift ถูกนำเข้าและอัปเดตสดๆ ภายใน Transaction สมบูรณ์แล้ว
      // สั่ง Checkpoint WAL เพื่อ Flush ทุก Page ลงไฟล์อย่างปลอดภัยโดยไม่รบกวน File Locks
      try {
        await db.customStatement('PRAGMA wal_checkpoint(TRUNCATE);');
      } catch (_) {}
      return true;
    }

    if (localDb == null) return false;

    // Fallback: เขียนทับไฟล์ฐานข้อมูลเมื่อไม่สามารถทำ Live injection ได้
    try {
      await db.customStatement('PRAGMA wal_checkpoint(TRUNCATE);');
    } catch (_) {}

    await localDb.writeAsBytes(dbBytesToWrite, flush: true);

    try {
      final walFile = File('${localDb.path}-wal');
      final shmFile = File('${localDb.path}-shm');
      if (await walFile.exists()) await walFile.delete();
      if (await shmFile.exists()) await shmFile.delete();
    } catch (_) {}

    return true;
  }

  Future<void> _insertTableRows(String table, List<Map<String, dynamic>> rows) async {
    if (rows.isEmpty) return;

    // If restoring categories, ensure sort_order preserves backup row order if all are 0 or null
    if (table == 'categories') {
      final allZeroOrNull = rows.every((r) => r['sort_order'] == null || r['sort_order'] == 0);
      if (allZeroOrNull) {
        for (var i = 0; i < rows.length; i++) {
          rows[i]['sort_order'] = i;
        }
      }
    }

    // ดึงรายชื่อคอลัมน์ที่มีอยู่จริงในโครงสร้างตารางปัจจุบัน
    final tableInfo = await db.customSelect('PRAGMA table_info("$table");').get();
    final validCols = tableInfo.map((r) => r.data['name'] as String).toSet();
    if (validCols.isEmpty) return;

    // Group rows by identical column signature so multi-row INSERT OR REPLACE stays safe
    // and respects SQLite's 999 bind parameter limit.
    final filteredRows = <Map<String, dynamic>>[];
    for (final row in rows) {
      final filteredMap = Map<String, dynamic>.from(row)
        ..removeWhere((k, _) => !validCols.contains(k));
      if (filteredMap.isNotEmpty) {
        filteredRows.add(filteredMap);
      }
    }
    if (filteredRows.isEmpty) return;

    final firstCols = filteredRows.first.keys.toList();
    final firstSig = firstCols.join('\x00');
    final allSameSchema = firstCols.isNotEmpty &&
        filteredRows.every((r) => r.length == firstCols.length && r.keys.join('\x00') == firstSig);

    if (allSameSchema) {
      final colCount = firstCols.length;
      final chunkSize = (900 ~/ colCount).clamp(1, 50);
      final colsSql = firstCols.map((c) => '"$c"').join(', ');
      final rowPlaceholder = '(${List.filled(colCount, '?').join(', ')})';

      for (var i = 0; i < filteredRows.length; i += chunkSize) {
        final end = (i + chunkSize < filteredRows.length) ? i + chunkSize : filteredRows.length;
        final chunk = filteredRows.sublist(i, end);
        final placeholdersSql = List.filled(chunk.length, rowPlaceholder).join(', ');
        final values = <dynamic>[];
        for (final row in chunk) {
          for (final c in firstCols) {
            values.add(row[c]);
          }
        }
        await db.customStatement(
          'INSERT OR REPLACE INTO "$table" ($colsSql) VALUES $placeholdersSql;',
          values,
        );
      }
      return;
    }

    // Fallback: single-row insert when rows have heterogeneous column sets
    for (final filteredMap in filteredRows) {
      final cols = filteredMap.keys.map((c) => '"$c"').join(', ');
      final placeholders = filteredMap.keys.map((_) => '?').join(', ');
      final values = filteredMap.values.toList();
      await db.customStatement(
        'INSERT OR REPLACE INTO "$table" ($cols) VALUES ($placeholders);',
        values,
      );
    }
  }

  /// ดึงแถวข้อมูลของตารางที่ระบุจาก [SqliteBackupData]
  List<Map<String, dynamic>> _rowsForTable(SqliteBackupData data, String table) {
    final fromAll = data.allTables[table];
    if (fromAll != null) return fromAll;
    switch (table) {
      case 'accounts':
        return data.accounts;
      case 'categories':
        return data.categories;
      case 'transactions':
        return data.transactions;
      case 'investment_portfolios':
        return data.investmentPortfolios;
      case 'assets':
        return data.assets;
      case 'insurance_policies':
        return data.insurancePolicies;
      case 'liabilities':
        return data.liabilities;
      case 'budgets':
        return data.budgets;
      case 'recurring_rules':
        return data.recurringRules;
      case 'projects':
        return data.projects;
      case 'credit_card_installments':
        return data.creditCardInstallments;
      case 'investment_lots':
        return data.investmentLots;
      case 'investment_sales':
        return data.investmentSales;
      case 'investment_incomes':
        return data.investmentIncomes;
      case 'tax_deductions':
        return data.taxDeductions;
      default:
        return const [];
    }
  }

  /// กู้คืนเฉพาะตารางที่เลือกจาก [SqliteBackupData] ลงใน Drift DB โดยไม่กระทบตารางอื่น
  Future<int> restoreSelectedTables(SqliteBackupData data, Set<String> targetTables) async {
    if (targetTables.isEmpty) return 0;

    int restoredRows = 0;
    final skipTables = {'sqlite_sequence', 'android_metadata'};
    final existingTables = await db.customSelect(
      "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' AND name NOT LIKE '_drift_%';",
    ).get();
    final validLocalTables = existingTables.map((r) => r.data['name'] as String).toSet();

    try {
      await db.customStatement('PRAGMA foreign_keys = OFF;');
      await db.transaction(() async {
        for (final table in targetTables) {
          if (skipTables.contains(table) ||
              table.startsWith('sqlite_') ||
              table.startsWith('_drift_') ||
              !validLocalTables.contains(table)) {
            continue;
          }
          final rows = _rowsForTable(data, table);
          await db.customStatement('DELETE FROM "$table";');
          if (rows.isNotEmpty) {
            await _insertTableRows(table, rows);
            restoredRows += rows.length;
          }
        }
      });
    } catch (e) {
      debugPrint('Error restoring selected tables to drift: $e');
      rethrow;
    } finally {
      try {
        await db.customStatement('PRAGMA foreign_keys = ON;');
      } catch (_) {}
    }

    try {
      final touchedTables = db.allTables.where((t) => targetTables.contains(t.actualTableName)).toSet();
      if (touchedTables.isNotEmpty) {
        db.markTablesUpdated(touchedTables);
      }
      db.transactionsDao.onLedgerModified?.call();
    } catch (_) {}

    return restoredRows;
  }

  /// เขียนทับข้อมูลทุกตารางลง Drift DB ที่กำลังรันอยู่สดๆ เพื่อให้อัปเดตทันที
  Future<void> _applyBackupDataToDrift(SqliteBackupData data) async {
    try {
      await db.customStatement('PRAGMA foreign_keys = OFF;');

      await db.transaction(() async {
        if (data.allTables.isNotEmpty) {
          final skipTables = {'sqlite_sequence', 'android_metadata'};
          for (final entry in data.allTables.entries) {
            final table = entry.key;
            if (skipTables.contains(table) || table.startsWith('sqlite_') || table.startsWith('_drift_')) {
              continue;
            }
            await db.customStatement('DELETE FROM "$table";');
            final rows = entry.value;
            if (rows.isNotEmpty) {
              await _insertTableRows(table, rows);
            }
          }
        } else {
          if (data.accounts.isNotEmpty) {
            await db.customStatement('DELETE FROM accounts;');
            await _insertTableRows('accounts', data.accounts);
          }
          if (data.categories.isNotEmpty) {
            await db.customStatement('DELETE FROM categories;');
            await _insertTableRows('categories', data.categories);
          }
          if (data.transactions.isNotEmpty) {
            await db.customStatement('DELETE FROM transactions;');
            await _insertTableRows('transactions', data.transactions);
          }
          if (data.investmentPortfolios.isNotEmpty) {
            await db.customStatement('DELETE FROM investment_portfolios;');
            await _insertTableRows('investment_portfolios', data.investmentPortfolios);
          }
          if (data.assets.isNotEmpty) {
            await db.customStatement('DELETE FROM assets;');
            await _insertTableRows('assets', data.assets);
          }
          if (data.insurancePolicies.isNotEmpty) {
            await db.customStatement('DELETE FROM insurance_policies;');
            await _insertTableRows('insurance_policies', data.insurancePolicies);
          }
          if (data.liabilities.isNotEmpty) {
            await db.customStatement('DELETE FROM liabilities;');
            await _insertTableRows('liabilities', data.liabilities);
          }
          if (data.budgets.isNotEmpty) {
            await db.customStatement('DELETE FROM budgets;');
            await _insertTableRows('budgets', data.budgets);
          }
          if (data.recurringRules.isNotEmpty) {
            await db.customStatement('DELETE FROM recurring_rules;');
            await _insertTableRows('recurring_rules', data.recurringRules);
          }
          if (data.projects.isNotEmpty) {
            await db.customStatement('DELETE FROM projects;');
            await _insertTableRows('projects', data.projects);
          }
          if (data.creditCardInstallments.isNotEmpty) {
            await db.customStatement('DELETE FROM credit_card_installments;');
            await _insertTableRows('credit_card_installments', data.creditCardInstallments);
          }
          if (data.investmentLots.isNotEmpty) {
            await db.customStatement('DELETE FROM investment_lots;');
            await _insertTableRows('investment_lots', data.investmentLots);
          }
          if (data.investmentSales.isNotEmpty) {
            await db.customStatement('DELETE FROM investment_sales;');
            await _insertTableRows('investment_sales', data.investmentSales);
          }
          if (data.investmentIncomes.isNotEmpty) {
            await db.customStatement('DELETE FROM investment_incomes;');
            await _insertTableRows('investment_incomes', data.investmentIncomes);
          }
          if (data.taxDeductions.isNotEmpty) {
            await db.customStatement('DELETE FROM tax_deductions;');
            await _insertTableRows('tax_deductions', data.taxDeductions);
          }
        }
      });
    } catch (e) {
      debugPrint('Error applying backup data to drift: $e');
      rethrow;
    } finally {
      try {
        await db.customStatement('PRAGMA foreign_keys = ON;');
        await db.customStatement('PRAGMA user_version = ${db.schemaVersion};');
      } catch (_) {}
    }

    try {
      db.markTablesUpdated(db.allTables.toSet());
      db.transactionsDao.onLedgerModified?.call();
    } catch (_) {}
  }

  /// สร้างไฟล์สำรองฉุกเฉินของฐานข้อมูลปัจจุบัน (เรียกใช้ได้จากภายนอกก่อนการเขียนทับ)
  Future<void> createSafetyBackupSnapshot() async {
    if (kIsWeb) return;
    try {
      await db.customStatement('PRAGMA wal_checkpoint(TRUNCATE);');
    } catch (_) {}
    try {
      final localDb = await getLocalDatabaseFile();
      if (localDb != null && await localDb.exists()) {
        await _createSafetyBackup(localDb);
      }
    } catch (_) {}
  }

  /// สร้างไฟล์สำรองฉุกเฉิน (Safety Backup) ก่อนเขียนทับ
  Future<void> _createSafetyBackup(File localDb) async {
    if (!await localDb.exists()) return;
    try {
      final dir = await _getSafetyBackupDir();
      final nowStr = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
      final backupFile = File(p.join(dir.path, 'safety_backup_$nowStr.db'));
      await localDb.copy(backupFile.path);

      // Clean up old safety backups, keep last 10
      final allFiles = dir.listSync().whereType<File>().toList();
      if (allFiles.length > 10) {
        allFiles.sort((a, b) => a.lastModifiedSync().compareTo(b.lastModifiedSync()));
        for (var i = 0; i < allFiles.length - 10; i++) {
          try {
            await allFiles[i].delete();
          } catch (_) {}
        }
      }
    } catch (_) {}
  }

  Future<Directory> _getSafetyBackupDir() async {
    final docDir = await getApplicationDocumentsDirectory();
    final safetyDir = Directory(p.join(docDir.path, 'safety_backups'));
    if (!await safetyDir.exists()) {
      await safetyDir.create(recursive: true);
    }
    return safetyDir;
  }

  /// ดึงรายการไฟล์สำรองฉุกเฉินทั้งหมด
  Future<List<SafetyBackupItem>> getSafetyBackups() async {
    if (kIsWeb) return [];
    try {
      final dir = await _getSafetyBackupDir();
      final files = dir.listSync().whereType<File>().toList();
      files.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));

      return files.map((f) {
        return SafetyBackupItem(
          path: f.path,
          fileName: p.basename(f.path),
          createdAt: f.lastModifiedSync(),
          sizeBytes: f.lengthSync(),
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }

  /// ย้อนกลับไปใช้ไฟล์สำรองฉุกเฉิน
  Future<bool> rollbackSafetyBackup(String backupFilePath) async {
    return restoreDatabase(filePath: backupFilePath);
  }

  static bool isInvalidOrSystemPath(String rawPath) {
    final trimmed = rawPath.trim();
    if (trimmed.isEmpty || trimmed == '/' || trimmed == r'\') return true;
    final lower = trimmed.toLowerCase();
    if (lower.startsWith('content://') || lower.startsWith('file://')) return true;
    if (lower == '/myfinance_backup' ||
        lower == '/proc' ||
        lower.startsWith('/proc/') ||
        lower == '/sys' ||
        lower.startsWith('/sys/') ||
        lower == '/system' ||
        lower.startsWith('/system/') ||
        lower == '/vendor' ||
        lower.startsWith('/vendor/')) {
      return true;
    }
    return false;
  }

  /// เส้นทางโฟลเดอร์สำรองข้อมูลอัตโนมัติในเครื่อง (ใช้งานได้บน Android และ Desktop โดยไม่ติดสิทธิ์)
  Future<String> getDefaultAutoBackupDirectoryPath() async {
    Directory? baseDir;
    if (!kIsWeb && Platform.isAndroid) {
      try {
        baseDir = await getExternalStorageDirectory();
      } catch (_) {}
    }
    baseDir ??= await getApplicationDocumentsDirectory();
    return p.join(baseDir.path, 'MyFinance_Backup');
  }

  /// ตั้งค่าใช้โฟลเดอร์สำรองข้อมูลอัตโนมัติในเครื่องทันที
  Future<String> setDefaultAutoBackupDirectory() async {
    final defaultPath = await getDefaultAutoBackupDirectoryPath();
    return setDesignatedBackupDirectory(defaultPath);
  }

  /// แชร์ไฟล์สำรองข้อมูล (.db) ไปยังแอปอื่น เช่น Google Drive
  Future<void> shareBackupFile(String filePath, {bool isThai = true}) async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw Exception(isThai ? 'ไม่พบไฟล์สำรองข้อมูล' : 'Backup file not found');
    }
    final xFile = XFile(
      file.path,
      mimeType: 'application/octet-stream',
      name: p.basename(file.path),
    );
    await Share.shareXFiles(
      [xFile],
      text: isThai ? 'ไฟล์สำรองข้อมูล OURS (${p.basename(file.path)})' : 'OURS Backup (${p.basename(file.path)})',
    );
  }

  /// อ่านโฟลเดอร์สำหรับสำรองข้อมูลที่ผู้ใช้ตั้งค่าไว้
  Future<String?> getDesignatedBackupDirectory() async {
    if (kIsWeb) return null;
    final prefs = await SharedPreferences.getInstance();
    final path = prefs.getString(designatedFolderKey);
    if (path == null || path.trim().isEmpty || isInvalidOrSystemPath(path)) return null;
    final dir = Directory(path);
    if (!await dir.exists()) {
      try {
        await dir.create(recursive: true);
      } catch (_) {
        return null;
      }
    }
    return dir.path;
  }

  /// กำหนดและจดจำโฟลเดอร์สำหรับสำรองข้อมูลอัตโนมัติ
  Future<String> setDesignatedBackupDirectory(String folderPath) async {
    final trimmed = folderPath.trim();
    if (isInvalidOrSystemPath(trimmed)) {
      throw const BackupFolderAccessException(
        'cloud_or_readonly',
        'ไม่สามารถเขียนไฟล์ลงโฟลเดอร์คลาวด์ (เช่น Google Drive) หรือโฟลเดอร์ระบบได้โดยตรง',
      );
    }

    final prefs = await SharedPreferences.getInstance();
    var targetDir = Directory(trimmed);
    final baseName = p.basename(targetDir.path).toLowerCase();
    if (!baseName.contains('myfinance')) {
      targetDir = Directory(p.join(targetDir.path, 'MyFinance_Backup'));
    }
    if (isInvalidOrSystemPath(targetDir.path)) {
      throw const BackupFolderAccessException(
        'cloud_or_readonly',
        'ไม่สามารถเขียนไฟล์ลงโฟลเดอร์คลาวด์หรือโฟลเดอร์ระบบได้โดยตรง',
      );
    }

    try {
      if (!await targetDir.exists()) {
        await targetDir.create(recursive: true);
      }
      // Probe write permission before saving preference
      final probeFile = File(p.join(targetDir.path, '.myfinance_write_test'));
      await probeFile.writeAsString('ok', flush: true);
      if (await probeFile.exists()) {
        await probeFile.delete();
      }
    } on FileSystemException catch (e) {
      final code = e.osError?.errorCode;
      if (code == 30) {
        throw const BackupFolderAccessException(
          'cloud_or_readonly',
          'ระบบไฟล์ไม่อนุญาตให้เขียนลงโฟลเดอร์นี้ (เช่น โฟลเดอร์เสมือนของ Google Drive)',
        );
      }
      if (code == 13) {
        throw const BackupFolderAccessException(
          'permission_denied',
          'ไม่มีสิทธิ์เข้าถึงโฟลเดอร์ที่เลือก กรุณาเลือกโฟลเดอร์ในเครื่องหรือใช้โฟลเดอร์สำรองอัตโนมัติ',
        );
      }
      throw BackupFolderAccessException(
        'permission_denied',
        'ไม่สามารถเข้าถึงโฟลเดอร์นี้ได้: ${e.message}',
      );
    }

    await prefs.setString(designatedFolderKey, targetDir.path);
    try {
      // ทำการสำรองข้อมูลลงโฟลเดอร์นี้ทันที 1 เวอร์ชั่น
      await saveRollingBackup(customFolderPath: targetDir.path);
    } on FileSystemException catch (e) {
      await prefs.remove(designatedFolderKey);
      throw BackupFolderAccessException(
        e.osError?.errorCode == 30 ? 'cloud_or_readonly' : 'permission_denied',
        'ไม่สามารถเขียนไฟล์สำรองลงโฟลเดอร์นี้ได้: ${e.message}',
      );
    }
    return targetDir.path;
  }

  /// ล้างการตั้งค่าโฟลเดอร์สำรองข้อมูล
  Future<void> clearDesignatedBackupDirectory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(designatedFolderKey);
  }

  /// ทำการสำรองข้อมูลลงโฟลเดอร์ปลายทางที่กำหนด และดูแลให้มี 3 เวอร์ชั่นล่าสุดเสมอ
  Future<String?> saveRollingBackup({String? customFolderPath, File? customSourceDb}) async {
    if (kIsWeb) return null;

    final folderPath = customFolderPath ?? await getDesignatedBackupDirectory();
    if (folderPath == null || folderPath.isEmpty) return null;

    final targetDir = Directory(folderPath);
    if (!await targetDir.exists()) {
      await targetDir.create(recursive: true);
    }

    // Flush WAL checkpoint เพื่อให้ข้อมูลล่าสุดลงไฟล์หลักครบ 100%
    try {
      await db.customStatement('PRAGMA wal_checkpoint(TRUNCATE);');
    } catch (_) {}

    final localDb = customSourceDb ?? await getLocalDatabaseFile();
    if (localDb == null || !await localDb.exists()) return null;

    final nowStr = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    var backupFileName = 'myfinance_backup_$nowStr.db';
    var targetFile = File(p.join(targetDir.path, backupFileName));
    if (await targetFile.exists()) {
      backupFileName = 'myfinance_backup_${nowStr}_${DateTime.now().millisecond}.db';
      targetFile = File(p.join(targetDir.path, backupFileName));
    }

    final rawBytes = await localDb.readAsBytes();
    final masterKey = await getOrCreateMasterBackupKey();
    final encryptedBytes = await BackupCryptoHelper.encryptDatabaseAsync(rawBytes, masterKey);
    await targetFile.writeAsBytes(encryptedBytes, flush: true);

    // ดูแลรักษาไฟล์สำรองให้มีเพียง 3 เวอร์ชั่นล่าสุด
    await _maintainRollingVersions(targetDir, keepCount: 3);

    return targetFile.path;
  }

  Future<void> _maintainRollingVersions(Directory dir, {int keepCount = 3}) async {
    try {
      final files = dir
          .listSync()
          .whereType<File>()
          .where((f) {
            final name = p.basename(f.path).toLowerCase();
            return name.startsWith('myfinance_backup_') && name.endsWith('.db');
          })
          .toList();

      if (files.length <= keepCount) return;

      // เรียงจากใหม่ไปเก่า (เวลาแก้ไขล่าสุดมาก่อน)
      files.sort((a, b) {
        final cmp = b.lastModifiedSync().compareTo(a.lastModifiedSync());
        if (cmp != 0) return cmp;
        return b.path.compareTo(a.path);
      });

      // ลบไฟล์ที่เกินโควตา 3 เวอร์ชั่นออก
      for (var i = keepCount; i < files.length; i++) {
        try {
          await files[i].delete();
        } catch (_) {}
      }
    } catch (_) {}
  }

  /// ดึงรายการไฟล์สำรอง 3 เวอร์ชั่นล่าสุดในโฟลเดอร์หลัก
  Future<List<RollingBackupItem>> getRollingBackupsInDesignatedDirectory({String? customFolderPath}) async {
    if (kIsWeb) return [];

    final folderPath = customFolderPath ?? await getDesignatedBackupDirectory();
    if (folderPath == null || folderPath.isEmpty) return [];

    final dir = Directory(folderPath);
    if (!await dir.exists()) return [];

    try {
      final files = dir
          .listSync()
          .whereType<File>()
          .where((f) {
            final name = p.basename(f.path).toLowerCase();
            return (name.startsWith('myfinance_backup_') || name.startsWith('myfinance')) &&
                (name.endsWith('.db') || name.endsWith('.sqlite'));
          })
          .toList();

      files.sort((a, b) {
        final cmp = b.lastModifiedSync().compareTo(a.lastModifiedSync());
        if (cmp != 0) return cmp;
        return b.path.compareTo(a.path);
      });

      final limited = files.take(3).toList();
      return List.generate(limited.length, (index) {
        final f = limited[index];
        return RollingBackupItem(
          path: f.path,
          fileName: p.basename(f.path),
          createdAt: f.lastModifiedSync(),
          sizeBytes: f.lengthSync(),
          versionOrder: index + 1,
        );
      });
    } catch (_) {
      return [];
    }
  }

  /// สั่งสำรองข้อมูลอัตโนมัติ (พร้อม Debounce 1.5 วินาที เพื่อประสิทธิภาพ)
  void triggerAutoBackup() {
    if (kIsWeb) return;
    _autoBackupDebounceTimer?.cancel();
    _autoBackupDebounceTimer = Timer(const Duration(milliseconds: 1500), () async {
      try {
        await saveRollingBackup();
      } catch (e) {
        debugPrint('Auto-backup error: $e');
      }
    });
  }
}
