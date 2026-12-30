import 'dart:convert';
import 'package:archive/archive.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import '../database/app_database.dart';
import '../services/backup_restore_service.dart';
import '../services/sqlite_reader/sqlite_reader.dart';

Map<String, dynamic> _encodeSnapshotPayloadInIsolate(Map<String, dynamic> args) {
  final rawBytes = args['rawBytes'] as Uint8List;
  final packagedAtIso = args['packagedAtIso'] as String;

  final archive = Archive();
  archive.addFile(ArchiveFile('database.sqlite', rawBytes.length, rawBytes));

  final metaMap = <String, dynamic>{
    'version': 1,
    'packaged_at': packagedAtIso,
  };
  final metaBytes = utf8.encode(jsonEncode(metaMap));
  archive.addFile(ArchiveFile('metadata.json', metaBytes.length, metaBytes));

  // Encode ZIP without inner deflation, then GZip once in background isolate to cut CPU time
  final zipData = ZipEncoder().encode(archive, level: Deflate.NO_COMPRESSION);
  if (zipData == null) {
    throw Exception('ไม่สามารถบีบอัดข้อมูลสำรองได้');
  }

  final compressed = GZipEncoder().encode(zipData);
  if (compressed == null) {
    throw Exception('ไม่สามารถบีบอัด GZip ได้');
  }

  final base64Payload = base64Encode(compressed);
  return {
    'base64Payload': base64Payload,
    'compressedSizeBytes': compressed.length,
  };
}

Map<String, dynamic> _decodeSnapshotPayloadInIsolate(String base64Payload) {
  final compressedBytes = base64Decode(base64Payload.trim());
  final decompressed = GZipDecoder().decodeBytes(compressedBytes);

  Uint8List sqliteBytes;
  Map<String, dynamic>? metadata;

  try {
    final archive = ZipDecoder().decodeBytes(decompressed);
    final dbFile = archive.findFile('database.sqlite');
    if (dbFile != null) {
      sqliteBytes = Uint8List.fromList(dbFile.content as List<int>);

      final metaFile = archive.findFile('metadata.json');
      if (metaFile != null) {
        try {
          final metaStr = utf8.decode(metaFile.content as List<int>);
          final decoded = jsonDecode(metaStr);
          if (decoded is Map<String, dynamic>) {
            metadata = decoded;
          }
        } catch (e) {
          debugPrint('[CloudSnapshot] Error decoding metadata: $e');
        }
      }
    } else {
      sqliteBytes = Uint8List.fromList(decompressed);
    }
  } catch (_) {
    sqliteBytes = Uint8List.fromList(decompressed);
  }

  return {
    'sqliteBytes': sqliteBytes,
    'metadata': metadata,
  };
}

class SnapshotPackResult {
  final String base64Payload;
  final int rawSizeBytes;
  final int compressedSizeBytes;

  const SnapshotPackResult({
    required this.base64Payload,
    required this.rawSizeBytes,
    required this.compressedSizeBytes,
  });
}

class CloudVaultSnapshotHelper {
  /// แพ็กฐานข้อมูล Drift SQLite ทั้งหมด (รวมตารางพอร์ตโฟลิโอ 25 ตาราง)
  /// บีบอัดเป็น GZip และแปลงเป็น Base64
  static Future<Uint8List> readCurrentDatabaseSqliteBytes(AppDatabase db) async {
    try {
      await db.customStatement('PRAGMA wal_checkpoint(TRUNCATE);');
    } catch (_) {}

    Uint8List? rawBytes;
    if (!kIsWeb) {
      try {
        final service = BackupRestoreService(db: db);
        final file = await service.getLocalDatabaseFile();
        if (file != null && await file.exists()) {
          rawBytes = await file.readAsBytes();
        }
      } catch (e) {
        debugPrint('[CloudSnapshot] local file read note: $e');
      }
    }

    if (rawBytes == null || rawBytes.isEmpty) {
      try {
        rawBytes = await dumpDriftDatabaseToSqliteBytes(db);
      } catch (e) {
        debugPrint('[CloudSnapshot] dumpDriftDatabaseToSqliteBytes note: $e');
      }
    }

    if (rawBytes == null || rawBytes.isEmpty) {
      throw Exception('ไม่สามารถดึงข้อมูลฐานข้อมูล SQLite ได้');
    }
    return rawBytes;
  }

  /// แพ็กฐานข้อมูล Drift SQLite ทั้งหมด (รวมตารางพอร์ตโฟลิโอ 25 ตาราง)
  /// บีบอัดเป็น GZip และแปลงเป็น Base64
  static Future<SnapshotPackResult> packDatabaseToCompressedBase64(AppDatabase db) async {
    final rawBytes = await readCurrentDatabaseSqliteBytes(db);

    final encoded = await compute(_encodeSnapshotPayloadInIsolate, {
      'rawBytes': rawBytes,
      'packagedAtIso': DateTime.now().toUtc().toIso8601String(),
    });

    return SnapshotPackResult(
      base64Payload: encoded['base64Payload'] as String,
      rawSizeBytes: rawBytes.length,
      compressedSizeBytes: encoded['compressedSizeBytes'] as int,
    );
  }

  /// แตก Base64 + GZip Snapshot ออกเป็นไบต์ SQLite ดิบสำหรับวิเคราะห์หรือเปรียบเทียบ
  static Future<Uint8List> decodeCompressedBase64ToSqliteBytes(String base64Payload) async {
    final extracted = await compute(_decodeSnapshotPayloadInIsolate, base64Payload);
    return extracted['sqliteBytes'] as Uint8List;
  }

  /// ถอดรหัส Base64 แตกไฟล์ GZip และกู้คืนฐานข้อมูล SQLite เข้าสู่เครื่อง
  static Future<bool> unpackCompressedBase64ToDatabase(String base64Payload, AppDatabase db) async {
    final extracted = await compute(_decodeSnapshotPayloadInIsolate, base64Payload);

    final service = BackupRestoreService(db: db);
    final ok = await service.restoreDatabase(bytes: extracted['sqliteBytes'] as Uint8List);
    return ok;
  }

  /// กู้คืนเฉพาะตารางที่ขาดหายจาก Master Snapshot โดยไม่ทับตารางอื่น
  static Future<int> unpackSelectedTablesFromCompressedBase64(
    String base64Payload,
    AppDatabase db,
    Set<String> targetTables, {
    bool restoreMedia = false,
  }) async {
    if (targetTables.isEmpty) return 0;

    final extracted = await compute(_decodeSnapshotPayloadInIsolate, base64Payload);
    int restoredCount = 0;

    final backupData = await readSqliteBackupData(extracted['sqliteBytes'] as Uint8List);
    final service = BackupRestoreService(db: db);
    restoredCount += await service.restoreSelectedTables(backupData, targetTables);

    return restoredCount;
  }

  static DateTime _parseSqliteDateTime(dynamic v) {
    if (v is DateTime) return v.toLocal();
    if (v is int) {
      return (v > 100000000000
              ? DateTime.fromMillisecondsSinceEpoch(v, isUtc: true)
              : DateTime.fromMillisecondsSinceEpoch(v * 1000, isUtc: true))
          .toLocal();
    }
    if (v is String && v.isNotEmpty) {
      final parsed = DateTime.tryParse(v);
      if (parsed != null) return parsed.toLocal();
    }
    return DateTime.now();
  }

  static DateTime? _parseNullableSqliteDateTime(dynamic v) {
    if (v == null) return null;
    if (v is String && v.isEmpty) return null;
    return _parseSqliteDateTime(v);
  }

  static bool _parseSqliteBool(dynamic v, {bool fallback = false}) {
    if (v is bool) return v;
    if (v is num) return v != 0;
    if (v is String) {
      final lower = v.toLowerCase();
      if (lower == 'true' || lower == '1') return true;
      if (lower == 'false' || lower == '0') return false;
    }
    return fallback;
  }

  /// ผสานคืนข้อมูลไอคอนบัญชี/หมวดหมู่/สินทรัพย์ และการจัดพอร์ตการลงทุนที่ขาดหาย
  /// จาก Cloud Master Snapshot หลังจากซิงค์แบบตาราง (โดยไม่เขียนทับค่าที่มีอยู่แล้วในเครื่อง)
  static Future<int> mergeMissingMetadataFromCompressedBase64(
    String base64Payload,
    AppDatabase db,
  ) async {
    final extracted = await compute(_decodeSnapshotPayloadInIsolate, base64Payload);
    final backupData = await readSqliteBackupData(extracted['sqliteBytes'] as Uint8List);
    return mergeMissingMetadataFromBackupData(backupData, db);
  }

  @visibleForTesting
  static Future<int> mergeMissingMetadataFromBackupData(
    SqliteBackupData backupData,
    AppDatabase db,
  ) async {
    final snapAccounts = backupData.allTables['accounts'] ?? backupData.accounts;
    final snapCategories = backupData.allTables['categories'] ?? backupData.categories;
    final snapPortfolios =
        backupData.allTables['investment_portfolios'] ?? backupData.investmentPortfolios;
    final snapAssets = backupData.allTables['assets'] ?? backupData.assets;

    int repairedCount = 0;
    bool touchedPortfolios = false;
    bool touchedAccounts = false;
    bool touchedCategories = false;
    bool touchedAssets = false;

    await db.transaction(() async {
      // 1. Restore missing investment_portfolios first so asset.portfolioId references remain valid
      final existingPortfolios = await db.select(db.investmentPortfolios).get();
      final validPortfolioIds = <String>{for (final p in existingPortfolios) p.id};
      for (final row in snapPortfolios) {
        final pid = row['id'] as String?;
        final name = row['name'] as String?;
        if (pid == null || pid.isEmpty || name == null || name.isEmpty) continue;
        if (row['deleted_at'] != null) continue;
        if (!validPortfolioIds.contains(pid)) {
          await db.into(db.investmentPortfolios).insert(
                InvestmentPortfoliosCompanion.insert(
                  id: pid,
                  name: name,
                  description: Value(row['description'] as String?),
                  color: Value(row['color'] as String?),
                  isDefault: Value(_parseSqliteBool(row['is_default'])),
                  syncVersion: Value((row['sync_version'] as num?)?.toInt() ?? 1),
                  createdAt: _parseSqliteDateTime(row['created_at']),
                  updatedAt: _parseSqliteDateTime(row['updated_at']),
                  deletedAt: Value(_parseNullableSqliteDateTime(row['deleted_at'])),
                ),
                mode: InsertMode.insertOrIgnore,
              );
          validPortfolioIds.add(pid);
          repairedCount++;
          touchedPortfolios = true;
        }
      }

      // 2. Restore missing account icons (and is_default flag if needed)
      if (snapAccounts.isNotEmpty) {
        final localAccounts = await db.select(db.accounts).get();
        final localAccountMap = {for (final a in localAccounts) a.id: a};
        for (final row in snapAccounts) {
          final id = row['id'] as String?;
          if (id == null) continue;
          final local = localAccountMap[id];
          if (local == null) continue;

          final snapIcon = row['icon'] as String?;
          final needsIcon = (local.icon == null || local.icon!.isEmpty) &&
              snapIcon != null &&
              snapIcon.isNotEmpty;
          final snapIsDefault = _parseSqliteBool(row['is_default']);
          final needsDefault = !local.isDefault && snapIsDefault;

          if (needsIcon || needsDefault) {
            await (db.update(db.accounts)..where((a) => a.id.equals(id))).write(
              AccountsCompanion(
                icon: needsIcon ? Value(snapIcon) : const Value.absent(),
                isDefault: needsDefault ? const Value(true) : const Value.absent(),
              ),
            );
            repairedCount++;
            touchedAccounts = true;
          }
        }
      }

      // 3. Restore missing category icons, colors, Fix Cost exclusion, and sort order
      if (snapCategories.isNotEmpty) {
        final localCategories = await db.select(db.categories).get();
        final localCategoryMap = {for (final c in localCategories) c.id: c};
        for (final row in snapCategories) {
          final id = row['id'] as String?;
          if (id == null) continue;
          final local = localCategoryMap[id];
          if (local == null) continue;

          final snapIcon = row['icon'] as String?;
          final snapColor = row['color'] as String?;
          final snapExclude = _parseSqliteBool(row['exclude_from_budget']);
          final snapSortOrder = (row['sort_order'] as num?)?.toInt() ?? 0;

          final needsIcon = (local.icon == null || local.icon!.isEmpty) &&
              snapIcon != null &&
              snapIcon.isNotEmpty;
          final needsColor = (local.color == null || local.color!.isEmpty) &&
              snapColor != null &&
              snapColor.isNotEmpty;
          final needsExclude = !local.excludeFromBudget && snapExclude;
          final needsSortOrder = local.sortOrder == 0 && snapSortOrder > 0;

          if (needsIcon || needsColor || needsExclude || needsSortOrder) {
            await (db.update(db.categories)..where((c) => c.id.equals(id))).write(
              CategoriesCompanion(
                icon: needsIcon ? Value(snapIcon) : const Value.absent(),
                color: needsColor ? Value(snapColor) : const Value.absent(),
                excludeFromBudget: needsExclude ? const Value(true) : const Value.absent(),
                sortOrder: needsSortOrder ? Value(snapSortOrder) : const Value.absent(),
              ),
            );
            repairedCount++;
            touchedCategories = true;
          }
        }
      }

      // 4. Restore missing asset portfolio_id and icon
      if (snapAssets.isNotEmpty) {
        final localAssets = await db.select(db.assets).get();
        final localAssetMap = {for (final a in localAssets) a.id: a};
        for (final row in snapAssets) {
          final id = row['id'] as String?;
          if (id == null) continue;
          final local = localAssetMap[id];
          if (local == null) continue;

          final snapPid = row['portfolio_id'] as String?;
          final snapIcon = row['icon'] as String?;
          final needsPortfolio = (local.portfolioId == null || local.portfolioId!.isEmpty) &&
              snapPid != null &&
              snapPid.isNotEmpty &&
              validPortfolioIds.contains(snapPid);
          final needsIcon = (local.icon == null || local.icon!.isEmpty) &&
              snapIcon != null &&
              snapIcon.isNotEmpty;

          if (needsPortfolio || needsIcon) {
            await (db.update(db.assets)..where((a) => a.id.equals(id))).write(
              AssetsCompanion(
                portfolioId: needsPortfolio ? Value(snapPid) : const Value.absent(),
                icon: needsIcon ? Value(snapIcon) : const Value.absent(),
              ),
            );
            repairedCount++;
            touchedAssets = true;
          }
        }
      }
    });

    if (repairedCount > 0) {
      final touched = <TableInfo>{
        if (touchedPortfolios) db.investmentPortfolios,
        if (touchedAccounts) db.accounts,
        if (touchedCategories) db.categories,
        if (touchedAssets) db.assets,
      };
      if (touched.isNotEmpty) {
        try {
          db.markTablesUpdated(touched);
        } catch (_) {}
      }
      try {
        db.transactionsDao.onLedgerModified?.call();
      } catch (_) {}
    }

    return repairedCount;
  }
}
