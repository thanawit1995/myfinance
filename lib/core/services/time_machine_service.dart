import 'dart:convert';
import 'dart:io';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../database/app_database.dart';
import '../sync/cloud_vault_snapshot_helper.dart';
import '../sync/sync_service.dart';
import 'sqlite_reader/sqlite_reader.dart';
import 'time_machine_diff_calculator.dart';

class TimeMachineCheckpoint {
  final String id;
  final DateTime createdAt;
  final String deviceName;
  final int txCount;
  final int sizeBytes;
  final String source; // 'cloud' | 'local'
  final String? label; // เช่น 'ก่อนย้อนเวลา'
  final String? localFilePath;
  final String? cloudRowId;

  const TimeMachineCheckpoint({
    required this.id,
    required this.createdAt,
    required this.deviceName,
    required this.txCount,
    required this.sizeBytes,
    required this.source,
    this.label,
    this.localFilePath,
    this.cloudRowId,
  });
}

/// จัดการจุดย้อนเวลาฉุกเฉิน (Time Machine) แบบอัตโนมัติเบื้องหลัง
/// - เก็บสูงสุด 10 จุดล่าสุดทั้งบน Cloud (Supabase) และพื้นที่ส่วนตัวในเครื่อง (ถ้าไม่ใช่ Web)
/// - ไม่มีปุ่มให้ผู้ใช้ต้องกดบันทึกเอง (Auto every >= 6 hours or cross-day on sync, plus Pre-Restore snapshot)
class TimeMachineService {
  static const int maxCheckpoints = 10;
  static const Duration minAutoInterval = Duration(hours: 6);
  static const String cloudIdPrefix = '__time_machine__:';
  static const String _prefLastCheckpointAt = 'time_machine_last_checkpoint_at';
  static const String _prefLastTxSignature = 'time_machine_last_tx_signature';

  static Future<Directory> _getLocalSnapshotDir() async {
    final appDir = await getApplicationSupportDirectory();
    final dir = Directory(p.join(appDir.path, 'time_machine_snapshots'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  static Future<String> _buildDataSignature(AppDatabase db) async {
    final txCount = await (db.selectOnly(db.transactions)
          ..addColumns([db.transactions.id.count()]))
        .map((row) => row.read(db.transactions.id.count()))
        .getSingle() ??
        0;
    final lotCount = await (db.selectOnly(db.investmentLots)
          ..addColumns([db.investmentLots.id.count()]))
        .map((row) => row.read(db.investmentLots.id.count()))
        .getSingle() ??
        0;
    final latestTxUpdated = await (db.selectOnly(db.transactions)
          ..addColumns([db.transactions.updatedAt.max()]))
        .map((row) => row.read(db.transactions.updatedAt.max()))
        .getSingle();
    return '$txCount|$lotCount|${latestTxUpdated?.toIso8601String() ?? 'none'}';
  }

  /// บันทึกจุดย้อนเวลาให้อัตโนมัติ (เบื้องหลัง)
  /// หาก `!force` จะบันทึกเฉพาะเมื่อข้อมูลเปลี่ยนและห่างจากจุดล่าสุด >= 6 ชั่วโมง (หรือข้ามวัน)
  static Future<bool>? _inFlightAutoCheckpoint;

  static Future<bool> maybeAutoCheckpoint({
    required AppDatabase db,
    SupabaseClient? supabase,
    String? userId,
    required String deviceName,
    bool force = false,
    String? label,
  }) async {
    if (!force && _inFlightAutoCheckpoint != null) {
      return _inFlightAutoCheckpoint!;
    }
    final future = _runMaybeAutoCheckpoint(
      db: db,
      supabase: supabase,
      userId: userId,
      deviceName: deviceName,
      force: force,
      label: label,
    );
    if (!force) {
      _inFlightAutoCheckpoint = future;
      future.whenComplete(() {
        if (identical(_inFlightAutoCheckpoint, future)) {
          _inFlightAutoCheckpoint = null;
        }
      });
    }
    return future;
  }

  static Future<bool> _runMaybeAutoCheckpoint({
    required AppDatabase db,
    SupabaseClient? supabase,
    String? userId,
    required String deviceName,
    bool force = false,
    String? label,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final now = DateTime.now();
      final signature = await _buildDataSignature(db);

      if (!force) {
        final lastIso = prefs.getString(_prefLastCheckpointAt);
        final lastSig = prefs.getString(_prefLastTxSignature);
        if (lastIso != null) {
          final lastAt = DateTime.tryParse(lastIso);
          if (lastAt != null) {
            final elapsed = now.difference(lastAt);
            final sameDay = lastAt.year == now.year &&
                lastAt.month == now.month &&
                lastAt.day == now.day;
            if (elapsed < minAutoInterval && sameDay) {
              return false;
            }
            if (lastSig == signature && elapsed < const Duration(hours: 24)) {
              return false;
            }
          }
        }
      }

      final txCount = await (db.selectOnly(db.transactions)
            ..addColumns([db.transactions.id.count()])
            ..where(db.transactions.deletedAt.isNull()))
          .map((row) => row.read(db.transactions.id.count()))
          .getSingle() ??
          0;

      // Skip creating automatic empty snapshots when DB has no transactions at all
      if (!force && txCount == 0) {
        return false;
      }

      final packResult = await CloudVaultSnapshotHelper.packDatabaseToCompressedBase64(db);
      final tsMs = now.toUtc().millisecondsSinceEpoch;
      final rowId = '$cloudIdPrefix$tsMs';
      final metaJson = jsonEncode({
        'device': deviceName,
        'tx': txCount,
        'size': packResult.rawSizeBytes,
        'created_at': now.toUtc().toIso8601String(),
        if (label != null && label.isNotEmpty) 'label': label,
      });

      bool savedAnywhere = false;

      // 1. Save to Cloud (Supabase projects table with __time_machine__: prefix)
      if (supabase != null && userId != null && userId.isNotEmpty) {
        try {
          final row = {
            'id': rowId,
            'user_id': userId,
            'name': metaJson,
            'description': packResult.base64Payload,
            'start_date': now.toUtc().toIso8601String(),
            'end_date': now.toUtc().toIso8601String(),
            'created_at': now.toUtc().toIso8601String(),
            'updated_at': now.toUtc().toIso8601String(),
          };
          try {
            await supabase.from('projects').upsert(row, onConflict: SyncService.multiUserConflictColumns);
          } catch (e) {
            if (SyncService.isLegacyConflictConstraintError(e)) {
              await supabase.from('projects').upsert(row, onConflict: 'id');
            } else {
              rethrow;
            }
          }
          savedAnywhere = true;
          await _pruneCloudCheckpoints(supabase, userId);
        } catch (e) {
          debugPrint('[TimeMachine] Cloud checkpoint save note: $e');
        }
      }

      // 2. Save to app-private local snapshot folder (Windows / Android offline safety net)
      if (!kIsWeb) {
        try {
          final dir = await _getLocalSnapshotDir();
          final file = File(p.join(dir.path, 'tm_$tsMs.json'));
          await file.writeAsString(jsonEncode({
            'id': rowId,
            'created_at': now.toUtc().toIso8601String(),
            'device': deviceName,
            'tx': txCount,
            'size': packResult.rawSizeBytes,
            if (label != null && label.isNotEmpty) 'label': label,
            'payload': packResult.base64Payload,
          }));
          savedAnywhere = true;
          await _pruneLocalCheckpoints(dir);
        } catch (e) {
          debugPrint('[TimeMachine] Local checkpoint save note: $e');
        }
      }

      if (savedAnywhere) {
        await prefs.setString(_prefLastCheckpointAt, now.toIso8601String());
        await prefs.setString(_prefLastTxSignature, signature);
      }
      return savedAnywhere;
    } catch (e) {
      debugPrint('[TimeMachine] maybeAutoCheckpoint error: $e');
      return false;
    }
  }

  static Future<void> _pruneCloudCheckpoints(SupabaseClient supabase, String userId) async {
    try {
      final rows = await supabase
          .from('projects')
          .select('id, created_at')
          .eq('user_id', userId)
          .like('id', '$cloudIdPrefix%')
          .order('created_at', ascending: false) as List<dynamic>;
      if (rows.length <= maxCheckpoints) return;

      final toDelete = rows
          .skip(maxCheckpoints)
          .map((r) => (r as Map<String, dynamic>)['id'] as String?)
          .whereType<String>()
          .toList();
      if (toDelete.isNotEmpty) {
        await supabase
            .from('projects')
            .delete()
            .eq('user_id', userId)
            .inFilter('id', toDelete);
      }
    } catch (e) {
      debugPrint('[TimeMachine] Cloud prune note: $e');
    }
  }

  static Future<void> _pruneLocalCheckpoints(Directory dir) async {
    try {
      final files = await dir
          .list()
          .where((e) => e is File && p.basename(e.path).startsWith('tm_'))
          .cast<File>()
          .toList();
      if (files.length <= maxCheckpoints) return;

      files.sort((a, b) => p.basename(b.path).compareTo(p.basename(a.path)));
      for (final oldFile in files.skip(maxCheckpoints)) {
        try {
          await oldFile.delete();
        } catch (_) {}
      }
    } catch (_) {}
  }

  /// ดึงรายการจุดย้อนเวลา (สูงสุด 10 จุดล่าสุด เรียงจากใหม่ไปเก่า)
  static Future<List<TimeMachineCheckpoint>> listCheckpoints({
    SupabaseClient? supabase,
    String? userId,
  }) async {
    final byId = <String, TimeMachineCheckpoint>{};

    // 1. Read local checkpoints first (instant)
    if (!kIsWeb) {
      try {
        final dir = await _getLocalSnapshotDir();
        final files = await dir
            .list()
            .where((e) => e is File && p.basename(e.path).startsWith('tm_'))
            .cast<File>()
            .toList();
        for (final file in files) {
          try {
            final raw = await file.readAsString();
            final map = jsonDecode(raw) as Map<String, dynamic>;
            final id = (map['id'] as String?) ?? p.basenameWithoutExtension(file.path);
            final createdAt = DateTime.tryParse(map['created_at'] as String? ?? '')?.toLocal() ??
                (await file.stat()).modified;
            byId[id] = TimeMachineCheckpoint(
              id: id,
              createdAt: createdAt,
              deviceName: (map['device'] as String?) ?? 'เครื่องนี้',
              txCount: (map['tx'] as num?)?.toInt() ?? 0,
              sizeBytes: (map['size'] as num?)?.toInt() ?? 0,
              source: 'local',
              label: map['label'] as String?,
              localFilePath: file.path,
            );
          } catch (_) {}
        }
      } catch (e) {
        debugPrint('[TimeMachine] Local list note: $e');
      }
    }

    // 2. Fetch cloud checkpoints (works across PC, Android, and Web)
    if (supabase != null && userId != null && userId.isNotEmpty) {
      try {
        final rows = await supabase
            .from('projects')
            .select('id, name, created_at, updated_at')
            .eq('user_id', userId)
            .like('id', '$cloudIdPrefix%')
            .order('created_at', ascending: false)
            .limit(maxCheckpoints) as List<dynamic>;

        for (final rawRow in rows) {
          final row = rawRow as Map<String, dynamic>;
          final id = row['id'] as String?;
          if (id == null || id.isEmpty) continue;

          Map<String, dynamic> meta = const {};
          try {
            final decoded = jsonDecode(row['name'] as String? ?? '{}');
            if (decoded is Map<String, dynamic>) meta = decoded;
          } catch (_) {}

          final createdAt = DateTime.tryParse(
                (meta['created_at'] as String?) ??
                    (row['created_at'] as String?) ??
                    (row['updated_at'] as String?) ??
                    '',
              )?.toLocal() ??
              DateTime.now();

          final existingLocal = byId[id];
          byId[id] = TimeMachineCheckpoint(
            id: id,
            createdAt: createdAt,
            deviceName: (meta['device'] as String?) ?? existingLocal?.deviceName ?? 'Cloud Vault',
            txCount: (meta['tx'] as num?)?.toInt() ?? existingLocal?.txCount ?? 0,
            sizeBytes: (meta['size'] as num?)?.toInt() ?? existingLocal?.sizeBytes ?? 0,
            source: 'cloud',
            label: (meta['label'] as String?) ?? existingLocal?.label,
            localFilePath: existingLocal?.localFilePath,
            cloudRowId: id,
          );
        }
      } catch (e) {
        debugPrint('[TimeMachine] Cloud list note: $e');
      }
    }

    final result = byId.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return result.take(maxCheckpoints).toList();
  }

  static Future<String?> _loadCheckpointBase64Payload({
    required TimeMachineCheckpoint checkpoint,
    SupabaseClient? supabase,
    String? userId,
  }) async {
    // Prefer local cached snapshot when available for speed
    if (!kIsWeb && checkpoint.localFilePath != null) {
      try {
        final file = File(checkpoint.localFilePath!);
        if (await file.exists()) {
          final decoded = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
          final payload = decoded['payload'] as String?;
          if (payload != null && payload.isNotEmpty) return payload;
        }
      } catch (_) {}
    }

    if (supabase != null && userId != null && userId.isNotEmpty && checkpoint.cloudRowId != null) {
      try {
        final row = await supabase
            .from('projects')
            .select('description')
            .eq('user_id', userId)
            .eq('id', checkpoint.cloudRowId!)
            .maybeSingle();
        if (row != null) {
          final payload = row['description'] as String?;
          if (payload != null && payload.isNotEmpty) return payload;
        }
      } catch (e) {
        debugPrint('[TimeMachine] Load cloud payload error: $e');
      }
    }

    return null;
  }

  /// วิเคราะห์ส่วนที่เปลี่ยนแปลงระหว่างข้อมูลปัจจุบันกับจุดย้อนเวลาที่เลือก
  static Future<TimeMachineDiffReport> inspectDiff({
    required AppDatabase db,
    required TimeMachineCheckpoint checkpoint,
    SupabaseClient? supabase,
    String? userId,
  }) async {
    final payload = await _loadCheckpointBase64Payload(
      checkpoint: checkpoint,
      supabase: supabase,
      userId: userId,
    );
    if (payload == null || payload.isEmpty) {
      throw Exception('ไม่พบไฟล์ข้อมูลของจุดย้อนเวลานี้');
    }

    final targetSqliteBytes = await CloudVaultSnapshotHelper.decodeCompressedBase64ToSqliteBytes(payload);
    final currentSqliteBytes = await CloudVaultSnapshotHelper.readCurrentDatabaseSqliteBytes(db);

    final targetData = await readSqliteBackupData(targetSqliteBytes);
    final currentData = await readSqliteBackupData(currentSqliteBytes);

    return TimeMachineDiffCalculator.compare(
      current: currentData,
      target: targetData,
    );
  }

  /// ย้อนข้อมูลกลับไปที่จุดเวลาที่เลือก
  /// 1) บันทึกจุด "ก่อนย้อนเวลา" ของปัจจุบันเก็บไว้ก่อนอัตโนมัติ
  /// 2) เขียนข้อมูลของจุดเวลาที่เลือกลงฐานข้อมูลเครื่อง
  /// 3) ซ่อมรายการซื้อหุ้น (Lot) ที่ตกหล่นอัตโนมัติ
  static Future<bool> restoreCheckpoint({
    required AppDatabase db,
    required TimeMachineCheckpoint checkpoint,
    SupabaseClient? supabase,
    String? userId,
    required String deviceName,
    Future<bool> Function()? pushRestoredToCloud,
  }) async {
    final payload = await _loadCheckpointBase64Payload(
      checkpoint: checkpoint,
      supabase: supabase,
      userId: userId,
    );
    if (payload == null || payload.isEmpty) {
      throw Exception('ไม่พบข้อมูลสำหรับย้อนกลับไปจุดเวลานี้');
    }

    // 1. Pre-restore safety checkpoint of current state
    await maybeAutoCheckpoint(
      db: db,
      supabase: supabase,
      userId: userId,
      deviceName: deviceName,
      force: true,
      label: 'ก่อนย้อนเวลา',
    );

    // 2. Unpack and restore local database
    final ok = await CloudVaultSnapshotHelper.unpackCompressedBase64ToDatabase(payload, db);
    if (!ok) return false;

    // 3. Self-heal any orphaned investment buy lots, sell sales, duplicates, and lot states
    try {
      await db.investmentsDao.repairOrphanedBuyLotsFromTransactions();
      await db.investmentsDao.deduplicateInvestmentLots();
      await db.investmentsDao.deduplicateInvestmentSales();
      await db.investmentsDao.repairOrphanedSellSalesFromTransactions();
      await db.investmentsDao.reconcileLotsWithActiveSales();
    } catch (e) {
      debugPrint('[TimeMachine] repairOrphanedBuyLots/Sells note: $e');
    }

    // 4. Push restored state to cloud if logged in
    if (pushRestoredToCloud != null) {
      try {
        await pushRestoredToCloud();
      } catch (e) {
        debugPrint('[TimeMachine] pushRestoredToCloud note: $e');
      }
    }

    return true;
  }
}
