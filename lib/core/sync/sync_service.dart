import 'dart:async';
import 'dart:math' as math;
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb, visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide TableUpdate;
import 'package:uuid/uuid.dart';
import '../database/app_database.dart';
import '../database/database_provider.dart';
import '../database/seed_data.dart';
import '../services/backup_restore_service.dart';
import '../services/time_machine_diff_calculator.dart';
import '../services/time_machine_service.dart';
import '../../features/recurring/domain/recurring_engine.dart';
import 'auth_service.dart';
import 'cloud_vault_snapshot_helper.dart';

// ─── Sync Status ─────────────────────────────────────────────────────────────

class TransactionManifestEntry {
  final DateTime updatedAt;
  final DateTime? deletedAt;

  const TransactionManifestEntry({
    required this.updatedAt,
    this.deletedAt,
  });
}

enum SyncStatus { idle, syncing, offline, error }

class SyncState {
  final SyncStatus status;
  final bool isBackgroundSyncing;
  final DateTime? lastSyncAt;
  final String? errorMessage;
  final String? masterDeviceName;
  final int totalSynced;
  final List<String> missingCloudTables;

  const SyncState({
    this.status = SyncStatus.idle,
    this.isBackgroundSyncing = false,
    this.lastSyncAt,
    this.errorMessage,
    this.masterDeviceName,
    this.totalSynced = 0,
    this.missingCloudTables = const [],
  });

  SyncState copyWith({
    SyncStatus? status,
    bool? isBackgroundSyncing,
    DateTime? lastSyncAt,
    String? errorMessage,
    bool clearError = false,
    String? masterDeviceName,
    int? totalSynced,
    List<String>? missingCloudTables,
  }) =>
      SyncState(
        status: status ?? this.status,
        isBackgroundSyncing: isBackgroundSyncing ?? this.isBackgroundSyncing,
        lastSyncAt: lastSyncAt ?? this.lastSyncAt,
        errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
        masterDeviceName: masterDeviceName ?? this.masterDeviceName,
        totalSynced: totalSynced ?? this.totalSynced,
        missingCloudTables: missingCloudTables ?? this.missingCloudTables,
      );
}

// ─── SyncService ─────────────────────────────────────────────────────────────

class SyncService extends StateNotifier<SyncState> {
  final SupabaseClient _supabase;
  final AppDatabase _db;
  final AuthService _auth;

  static const _prefLastSync = 'last_sync_timestamp';
  static const _prefDeviceId = 'myfinance_device_id';
  static const _prefForcePushNext = 'pref_force_push_next_sync';
  static const _prefQuickStartupSyncEnabled = 'pref_quick_startup_sync_enabled';
  static const _prefLastAppliedForcePushAt = 'pref_last_applied_force_push_at';

  /// รายชื่อตาราง SQLite ทั้ง 21 ตารางที่ซิงค์อัตโนมัติ (ครบ 100% ของข้อมูลผู้ใช้)
  static const Set<String> syncedTableNames = {
    'accounts',
    'categories',
    'investment_portfolios',
    'assets',
    'fx_rates',
    'asset_prices',
    'insurance_policies',
    'liabilities',
    'budgets',
    'recurring_rules',
    'projects',
    'credit_card_installments',
    'transactions',
    'investment_lots',
    'investment_sales',
    'investment_incomes',
    'tax_deductions',
    'foreign_remittances',
    'tax_residency_records',
    'financial_health_settings',
    'balance_snapshots',
  };

  /// รายชื่อตารางบน Supabase ที่ต้องล้างข้อมูลเก่าก่อนอัปโหลดใหม่ 100% ตอน Force Push (เรียงจากลูกไปแม่)
  static const List<String> forcePushResetTables = [
    'investment_sales',
    'investment_lots',
    'investment_incomes',
    'foreign_remittances',
    'tax_deductions',
    'credit_card_installments',
    'asset_prices',
    'balance_snapshots',
    'transactions',
  ];

  StreamSubscription? _connectivitySub;
  StreamSubscription? _authSub;
  StreamSubscription? _dbUpdatesSub;
  Timer? _autoSyncDebounceTimer;
  final Set<String> _pendingPushTables = <String>{};
  DateTime? _lastPushAt;
  bool _isPerformingSync = false;
  bool _isWritingFromSync = false;
  Completer<void>? _activeSyncCompleter;
  DateTime? _lastResumeSyncTime;
  void Function()? onSyncCompleted;

  void _setState(SyncState next) {
    if (mounted) {
      state = next;
    }
  }

  void _beginSyncLock() {
    _isPerformingSync = true;
    final prev = _activeSyncCompleter;
    if (prev != null && !prev.isCompleted) {
      prev.complete();
    }
    _activeSyncCompleter = Completer<void>();
  }

  void _endSyncLock() {
    _isPerformingSync = false;
    final c = _activeSyncCompleter;
    _activeSyncCompleter = null;
    if (c != null && !c.isCompleted) {
      c.complete();
    }
  }

  Future<bool> _waitForActiveSyncIfNeeded({Duration timeout = const Duration(seconds: 25)}) async {
    final deadline = DateTime.now().add(timeout);
    while (_isPerformingSync || state.status == SyncStatus.syncing) {
      final remaining = deadline.difference(DateTime.now());
      if (remaining <= Duration.zero) return false;
      final waiter = _activeSyncCompleter?.future;
      if (waiter == null) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      } else {
        await waiter.timeout(remaining, onTimeout: () {});
      }
    }
    return !_isPerformingSync && state.status != SyncStatus.syncing;
  }

  /// Returns true when a local config row (e.g. category, account, health setting)
  /// should be pushed over the cloud row. Prevents untouched seed rows on a fresh
  /// device from overwriting real user customizations on the cloud.
  @visibleForTesting
  static bool shouldPushRowOverCloud({
    required DateTime localUpdatedAt,
    DateTime? cloudUpdatedAt,
    DateTime? seedEpoch,
  }) {
    if (cloudUpdatedAt == null) return true;
    final localUtc = localUpdatedAt.toUtc();
    final cloudUtc = cloudUpdatedAt.toUtc();
    if (seedEpoch != null && !localUtc.isAfter(seedEpoch.toUtc().add(const Duration(seconds: 5)))) {
      return false;
    }
    return localUtc.isAfter(cloudUtc);
  }

  /// Checks whether [db] only contains untouched seed/default rows (no user data or customizations).
  /// Used on first login (`lastSync == null`) so a brand-new device pulls from cloud instead of
  /// pushing default rows over an existing account's Fix Cost categories and settings.
  @visibleForTesting
  static Future<bool> isDatabaseVirginSeedOnly(AppDatabase db) async {
    Future<bool> hasAnyRow(TableInfo table) async {
      final rows = await db.select(table).get();
      return rows.isNotEmpty;
    }

    if (await hasAnyRow(db.transactions)) return false;
    if (await hasAnyRow(db.budgets)) return false;
    if (await hasAnyRow(db.recurringRules)) return false;
    if (await hasAnyRow(db.assets)) return false;
    if (await hasAnyRow(db.liabilities)) return false;
    if (await hasAnyRow(db.insurancePolicies)) return false;
    if (await hasAnyRow(db.projects)) return false;
    if (await hasAnyRow(db.taxDeductions)) return false;
    if (await hasAnyRow(db.foreignRemittances)) return false;
    if (await hasAnyRow(db.investmentPortfolios)) return false;
    if (await hasAnyRow(db.investmentLots)) return false;
    if (await hasAnyRow(db.investmentSales)) return false;
    if (await hasAnyRow(db.investmentIncomes)) return false;

    final cats = await db.select(db.categories).get();
    for (final c in cats) {
      if (!c.isSystem ||
          c.deletedAt != null ||
          c.excludeFromBudget ||
          c.syncVersion > 1 ||
          !c.isActive ||
          c.sortOrder != 0) {
        return false;
      }
    }

    final accs = await db.select(db.accounts).get();
    for (final a in accs) {
      if (!SeedData.defaultSeedAccountIds.contains(a.id) ||
          a.deletedAt != null ||
          a.syncVersion > 1 ||
          a.isDefault ||
          !a.isActive) {
        return false;
      }
    }

    return true;
  }

  /// Checks whether another device performed a Force Push since our last applied reset.
  /// หากใช่ เครื่องนี้ควรดึงข้อมูลจากคลาวด์มาทับแทน (Force Pull) แทนการส่งของเก่ากลับขึ้นไป
  @visibleForTesting
  static bool shouldAutoForcePullOnCloudReset({
    DateTime? cloudForcePushAt,
    DateTime? localAppliedForcePushAt,
    String? cloudDeviceId,
    String? localDeviceId,
  }) {
    if (cloudForcePushAt == null) return false;
    if (cloudDeviceId != null && localDeviceId != null && cloudDeviceId == localDeviceId) {
      return false;
    }
    if (localAppliedForcePushAt != null && !cloudForcePushAt.isAfter(localAppliedForcePushAt)) {
      return false;
    }
    return true;
  }

  static const int _syncToleranceSeconds = 2;

  /// Computes which transaction IDs need to be pushed to Supabase or pulled down
  /// by comparing lightweight `(id, updatedAt, deletedAt)` manifests across devices.
  /// - Missing on cloud (and active locally) -> push
  /// - Missing locally (and active on cloud) -> pull
  /// - Present on both -> newer `updatedAt` wins (outside ±2s tolerance)
  @visibleForTesting
  static ({List<String> idsToPush, List<String> idsToPull}) computeTransactionReconciliationPlan({
    required Map<String, TransactionManifestEntry> localManifest,
    required Map<String, TransactionManifestEntry> cloudManifest,
    Duration tolerance = const Duration(seconds: _syncToleranceSeconds),
  }) {
    final idsToPush = <String>[];
    final idsToPull = <String>[];

    final allIds = <String>{...localManifest.keys, ...cloudManifest.keys};
    for (final id in allIds) {
      final local = localManifest[id];
      final cloud = cloudManifest[id];

      if (local != null && cloud == null) {
        if (local.deletedAt == null) {
          idsToPush.add(id);
        }
        continue;
      }

      if (local == null && cloud != null) {
        if (cloud.deletedAt == null) {
          idsToPull.add(id);
        }
        continue;
      }

      if (local != null && cloud != null) {
        final diff = local.updatedAt.difference(cloud.updatedAt);
        if (diff > tolerance) {
          idsToPush.add(id);
        } else if (diff < -tolerance) {
          idsToPull.add(id);
        } else if (local.deletedAt != null && cloud.deletedAt == null) {
          // Tie within tolerance where cloud is still active: keep active
          idsToPull.add(id);
        }
      }
    }

    idsToPush.sort();
    idsToPull.sort();
    return (idsToPush: idsToPush, idsToPull: idsToPull);
  }

  /// Nullifies dangling foreign-key references on pulled transaction rows so
  /// SQLite `PRAGMA foreign_keys = ON` never aborts an entire batch.
  @visibleForTesting
  static Map<String, dynamic> sanitizeTransactionForeignKeys(
    Map<String, dynamic> raw, {
    required Set<String> validAccountIds,
    required Set<String> validCategoryIds,
    required Set<String> validAssetIds,
    required Set<String> validBatchIds,
    required Set<String> validCurrencies,
  }) {
    final batchId = raw['import_batch_id'] as String?;
    final srcAccId = raw['source_account_id'] as String?;
    final dstAccId = raw['destination_account_id'] as String?;
    final catId = raw['category_id'] as String?;
    final assetId = raw['asset_id'] as String?;
    final cur = raw['currency_code'] as String?;

    final badBatch = batchId != null && !validBatchIds.contains(batchId);
    final badSrc = srcAccId != null && !validAccountIds.contains(srcAccId);
    final badDst = dstAccId != null && !validAccountIds.contains(dstAccId);
    final badCat = catId != null && !validCategoryIds.contains(catId);
    final badAsset = assetId != null && !validAssetIds.contains(assetId);
    final badCur = cur == null || !validCurrencies.contains(cur);

    if (!badBatch && !badSrc && !badDst && !badCat && !badAsset && !badCur) {
      return raw;
    }

    return {
      ...raw,
      if (badBatch) 'import_batch_id': null,
      if (badSrc) 'source_account_id': null,
      if (badDst) 'destination_account_id': null,
      if (badCat) 'category_id': null,
      if (badAsset) 'asset_id': null,
      if (badCur) 'currency_code': 'THB',
    };
  }

  /// คำนวณว่าหลังซิงค์เสร็จควรแจ้งเตือนหน้าจอให้โหลดข้อมูลใหม่หรือไม่
  /// จะแจ้งเฉพาะกรณีมีข้อมูลใหม่จากเครื่องอื่นหรือรายการเปลี่ยนแปลงจริงในเครื่องเท่านั้น
  @visibleForTesting
  static bool shouldNotifyUiAfterSync({
    required int pulledRows,
    required int repairedRows,
    required int dedupedRows,
    required int postedRecurring,
    bool didAutoForcePull = false,
  }) =>
      didAutoForcePull || (pulledRows + repairedRows + dedupedRows + postedRecurring) > 0;

  /// Determines whether investment sync must bypass the delta timestamp and pull
  /// all cloud lots/sales because local buy or sell transactions are missing child rows.
  @visibleForTesting
  static bool shouldForceFullPullInvestmentRecords({
    required bool hasOrphanedBuyTxs,
    required bool hasOrphanedSellTxs,
  }) =>
      hasOrphanedBuyTxs || hasOrphanedSellTxs;

  /// Guards an active local [InvestmentSale] from being overwritten by a cloud
  /// soft-delete when the parent sell transaction is still active and no replacement
  /// active sale exists on the cloud for that transaction.
  @visibleForTesting
  static bool shouldPreserveLocalActiveSaleOverCloudSoftDelete({
    required bool localSaleActive,
    required bool cloudSaleDeleted,
    required bool parentSellTxActive,
    required bool cloudHasAnotherActiveSaleForTx,
  }) =>
      localSaleActive &&
      cloudSaleDeleted &&
      parentSellTxActive &&
      !cloudHasAnotherActiveSaleForTx;

  /// Identifies active local [InvestmentSale] rows whose active parent sell transaction
  /// currently has no active sale rows on the cloud, so a healthy device (e.g. iPad)
  /// automatically heals missing or deleted October sales on Supabase during delta sync.
  @visibleForTesting
  static ({List<InvestmentSale> toPush, Set<String> bumpUpdatedIds}) selectMissingCloudSalesToPush({
    required List<InvestmentSale> activeLocalSales,
    required Set<String> activeSellTxIds,
    required Map<String, bool> cloudSaleIsDeletedById,
    required Set<String> cloudActiveSellTxIds,
    required Set<String> alreadyQueuedIds,
  }) {
    final toPush = <InvestmentSale>[];
    final bumpUpdatedIds = <String>{};

    for (final s in activeLocalSales) {
      if (alreadyQueuedIds.contains(s.id)) continue;
      if (!activeSellTxIds.contains(s.sellTransactionId)) continue;
      if (cloudActiveSellTxIds.contains(s.sellTransactionId)) continue;

      if (!cloudSaleIsDeletedById.containsKey(s.id)) {
        toPush.add(s);
      } else if (cloudSaleIsDeletedById[s.id] == true) {
        toPush.add(s);
        bumpUpdatedIds.add(s.id);
      }
    }

    return (toPush: toPush, bumpUpdatedIds: bumpUpdatedIds);
  }

  static const String multiUserConflictColumns = 'user_id,id';

  /// Checks whether a Supabase error indicates a legacy single-column PK `(id)`
  /// before the `(user_id, id)` composite PK migration has been applied (PostgreSQL 42P10).
  static bool isLegacyConflictConstraintError(Object error) {
    final msg = error.toString().toLowerCase();
    return msg.contains('42p10') ||
        msg.contains('no unique or exclusion constraint matching the on conflict');
  }

  /// Upserts user-scoped rows using composite conflict target `(user_id, id)` and
  /// transparently falls back to legacy `(id)` if the cloud schema hasn't run Phase 5 migration yet.
  Future<void> _upsertUserScopedRows(
    String tableName,
    dynamic payload, {
    String primaryConflict = multiUserConflictColumns,
    String fallbackConflict = 'id',
  }) async {
    try {
      await _supabase.from(tableName).upsert(payload, onConflict: primaryConflict);
    } catch (e) {
      if (isLegacyConflictConstraintError(e)) {
        await _supabase.from(tableName).upsert(payload, onConflict: fallbackConflict);
      } else {
        rethrow;
      }
    }
  }

  /// ตรวจสอบว่า error จาก Supabase เป็นกรณี "ยังไม่มีตารางนี้บนคลาวด์" (PostgREST PGRST205 / Postgres 42P01) หรือไม่
  @visibleForTesting
  static bool isMissingCloudTableError(Object error) {
    final msg = error.toString().toLowerCase();
    return msg.contains('pgrst205') ||
        msg.contains('42p01') ||
        msg.contains('could not find the table') ||
        msg.contains('does not exist') ||
        msg.contains('relation "public.');
  }

  /// เลือกธุรกรรมสำหรับ Force Push โดยรวมธุรกรรมปกติ (ยังไม่ลบ) และธุรกรรมที่ยังถูกอ้างอิงจากล็อต/รายการลงทุนที่ใช้งานอยู่
  @visibleForTesting
  static List<Transaction> selectForcePushTransactions(
    List<Transaction> allLocalTransactions,
    Set<String> requiredTransactionIds,
  ) {
    final seenIds = <String>{};
    final result = <Transaction>[];
    for (final tx in allLocalTransactions) {
      if (!seenIds.contains(tx.id) && (tx.deletedAt == null || requiredTransactionIds.contains(tx.id))) {
        seenIds.add(tx.id);
        result.add(tx);
      }
    }
    return result;
  }

  static void _recordIfMissingTable(Object error, String tableName, Set<String>? missingCloudTables) {
    if (missingCloudTables != null && isMissingCloudTableError(error)) {
      missingCloudTables.add(tableName);
    }
  }

  /// Applies a safety overlap buffer to delta pull timestamps so minor clock skew
  /// between devices never causes rows updated near [lastSync] to be skipped.
  static DateTime? computeClockSkewSafePullSince(
    DateTime? lastSync, {
    Duration buffer = const Duration(seconds: 60),
  }) {
    if (lastSync == null) return null;
    return lastSync.subtract(buffer);
  }

  /// Returns cloud row IDs that are not present in [localKeptIds] (for safe upsert-then-prune).
  static List<String> computeStaleCloudIds({
    required Iterable<String> cloudIds,
    required Set<String> localKeptIds,
  }) {
    final stale = <String>[];
    for (final id in cloudIds) {
      if (id.isNotEmpty && !id.startsWith('__') && !localKeptIds.contains(id)) {
        stale.add(id);
      }
    }
    return stale;
  }

  /// Paginated PostgREST fetch so tables exceeding 1,000 rows are never silently truncated.
  Future<List<dynamic>> _fetchAllCloudRows(
    String tableName,
    String userId, {
    String columns = '*',
    DateTime? updatedAfter,
    int pageSize = 1000,
  }) async {
    final allRows = <dynamic>[];
    var offset = 0;
    final effectiveAfter = computeClockSkewSafePullSince(updatedAfter);
    final effectiveAfterIso = effectiveAfter?.toUtc().toIso8601String();

    while (true) {
      var filter = _supabase.from(tableName).select(columns).eq('user_id', userId);
      if (effectiveAfterIso != null) {
        filter = filter.gt('updated_at', effectiveAfterIso);
      }
      final page = await filter
          .order('id', ascending: true)
          .range(offset, offset + pageSize - 1) as List<dynamic>;
      allRows.addAll(page);
      if (page.length < pageSize) break;
      offset += pageSize;
    }
    return allRows;
  }

  /// Safely deletes only stale cloud rows (those not in [localKeptIds]) in chunks,
  /// executed strictly AFTER local rows have already been upserted to cloud.
  Future<void> _pruneStaleCloudRows(
    String tableName,
    String userId,
    Set<String> localKeptIds,
  ) async {
    try {
      final existingCloud = await _fetchAllCloudRows(
        tableName,
        userId,
        columns: 'id',
      );
      final cloudIds = existingCloud
          .map((r) => (r as Map<String, dynamic>)['id'] as String?)
          .whereType<String>();
      final staleIds = computeStaleCloudIds(
        cloudIds: cloudIds,
        localKeptIds: localKeptIds,
      );
      if (staleIds.isEmpty) return;
      const chunkSize = 150;
      for (var i = 0; i < staleIds.length; i += chunkSize) {
        final chunk = staleIds.sublist(i, math.min(i + chunkSize, staleIds.length));
        await _supabase.from(tableName).delete().eq('user_id', userId).inFilter('id', chunk);
      }
    } catch (e) {
      debugPrint('[Sync] Prune stale rows note ($tableName): $e');
    }
  }

  /// ตั้งค่าสถานะเปิด-ปิด Quick Startup Sync
  static Future<void> setQuickStartupSyncEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefQuickStartupSyncEnabled, enabled);
  }

  /// ตรวจสอบว่า Quick Startup Sync เปิดอยู่หรือไม่ (ค่าเริ่มต้น: true)
  static Future<bool> isQuickStartupSyncEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_prefQuickStartupSyncEnabled) ?? true;
  }

  /// ตั้งค่าสถานะให้การเชื่อมต่อครั้งถัดไปทำ Force Push (เขียนทับคลาวด์) แทนการดึงข้อมูลเก่า
  static Future<void> markForcePushNext() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefForcePushNext, true);
    debugPrint('[Sync] Marked force_push_next_sync = true');
  }

  /// ตรวจสอบว่ามีการตั้งค่าให้ Force Push ในครั้งถัดไปหรือไม่
  static Future<bool> isForcePushNextMarked() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_prefForcePushNext) ?? false;
  }

  SyncService(this._supabase, this._db, this._auth)
      : super(const SyncState()) {
    _init();
  }

  Future<String> _getOrCreateDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    var devId = prefs.getString(_prefDeviceId);
    if (devId == null || devId.isEmpty) {
      devId = const Uuid().v4();
      await prefs.setString(_prefDeviceId, devId);
    }
    return devId;
  }

  String _getDeviceDisplayName() {
    if (kIsWeb) return 'Web Browser / PC';
    return 'Mobile / Tablet';
  }

  Future<void> _init() async {
    final prefs = await SharedPreferences.getInstance();
    final ts = prefs.getString(_prefLastSync);
    if (ts != null) {
      _setState(state.copyWith(lastSyncAt: DateTime.tryParse(ts)));
    }

    _connectivitySub = Connectivity().onConnectivityChanged.listen((results) async {
      final online = results.any((r) => r != ConnectivityResult.none);
      if (online && _auth.isLoggedIn) {
        final p = await SharedPreferences.getInstance();
        if (p.getBool(_prefForcePushNext) ?? false) {
          await forcePushLocalToCloud();
        } else if (p.getBool(_prefQuickStartupSyncEnabled) ?? true) {
          await quickStartupSync(silent: true);
        }
      } else if (!online) {
        _setState(state.copyWith(status: SyncStatus.offline));
      }
    });

    _authSub = _supabase.auth.onAuthStateChange.listen((data) async {
      if (data.session != null) {
        final p = await SharedPreferences.getInstance();
        if (p.getBool(_prefForcePushNext) ?? false) {
          await forcePushLocalToCloud();
        } else if (p.getBool(_prefQuickStartupSyncEnabled) ?? true) {
          await quickStartupSync(silent: true);
        }
      } else {
        _setState(const SyncState());
      }
    });

    _initAutoSync();

    if (_auth.isLoggedIn) {
      final p = await SharedPreferences.getInstance();
      if (p.getBool(_prefForcePushNext) ?? false) {
        await forcePushLocalToCloud();
      } else if (p.getBool(_prefQuickStartupSyncEnabled) ?? true) {
        await quickStartupSync(silent: true);
      }
    }
  }

  void _initAutoSync() {
    // 1. Listen for local database modifications -> silent push-only with 4s debounce
    //    No periodic polling timer while using the app to prevent unexpected screen refreshes.
    _dbUpdatesSub = _db.tableUpdates().listen(_onDatabaseChanged);
  }

  void _onDatabaseChanged(Set<TableUpdate> updates) {
    if (_isWritingFromSync) return;
    if (!_auth.isLoggedIn) return;

    for (final u in updates) {
      if (syncedTableNames.contains(u.table)) {
        _pendingPushTables.add(u.table);
      }
    }
    if (_pendingPushTables.isEmpty) return;

    _scheduleAutoSyncPush();
  }

  void _scheduleAutoSyncPush({Duration delay = const Duration(seconds: 4)}) {
    _autoSyncDebounceTimer?.cancel();
    _autoSyncDebounceTimer = Timer(delay, () async {
      if (!_auth.isLoggedIn || _pendingPushTables.isEmpty) return;
      if (_isPerformingSync || state.status == SyncStatus.syncing) {
        // Defer instead of dropping pending user edits while another sync is active
        _scheduleAutoSyncPush(delay: const Duration(seconds: 3));
        return;
      }
      final tablesToPush = Set<String>.from(_pendingPushTables);
      _pendingPushTables.clear();
      debugPrint('[Sync] Silent push triggered for: ${tablesToPush.join(", ")}...');
      await pushLocalChangesSilently(tablesToPush);
    });
  }

  /// ส่งเฉพาะข้อมูลที่เพิ่งแก้ไขในเครื่องขึ้นคลาวด์แบบเงียบๆ
  /// ไม่ดึงข้อมูลซ้ำ ไม่โชว์ตัวหมุน และไม่สั่งรีเฟรชหน้าจอเพราะ UI ในเครื่องอัปเดตแล้ว
  Future<void> pushLocalChangesSilently(Set<String> tablesToPush) async {
    if (!_auth.isLoggedIn || tablesToPush.isEmpty) return;
    if (state.status == SyncStatus.syncing || _isPerformingSync) {
      _pendingPushTables.addAll(tablesToPush);
      _scheduleAutoSyncPush(delay: const Duration(seconds: 3));
      return;
    }

    final userId = _auth.currentUser!.id;
    // Use dedicated _lastPushAt with a 10s safety overlap so fast consecutive writes are never missed.
    final basePushSince = _lastPushAt ?? state.lastSyncAt ?? DateTime.now().subtract(const Duration(minutes: 5));
    final pushSince = basePushSince.subtract(const Duration(seconds: 10));

    _beginSyncLock();
    _setState(state.copyWith(isBackgroundSyncing: true));
    bool pushSucceeded = false;

    try {
      // Push parent tables before child tables
      if (tablesToPush.contains('accounts')) {
        await _syncAccounts(userId, pushSince, pushOnly: true);
      }
      if (tablesToPush.contains('categories')) {
        await _syncCategories(userId, pushSince, pushOnly: true);
      }
      if (tablesToPush.contains('investment_portfolios')) {
        await _syncInvestmentPortfolios(userId, pushSince, pushOnly: true);
      }
      if (tablesToPush.contains('fx_rates')) {
        await _syncFxRates(userId, pushSince, pushOnly: true);
      }
      if (tablesToPush.contains('insurance_policies')) {
        await _syncInsurance(userId, pushSince, pushOnly: true);
      }
      if (tablesToPush.contains('liabilities')) {
        await _syncLiabilities(userId, pushSince, pushOnly: true);
      }
      if (tablesToPush.contains('projects')) {
        await _syncProjects(userId, pushSince, pushOnly: true);
      }
      if (tablesToPush.contains('tax_residency_records')) {
        await _syncTaxResidencyRecords(userId, pushSince, pushOnly: true);
      }
      if (tablesToPush.contains('financial_health_settings')) {
        await _syncFinancialHealthSettings(userId, pushSince, pushOnly: true);
      }
      if (tablesToPush.contains('assets')) {
        await _syncAssets(userId, pushSince, pushOnly: true);
      }
      if (tablesToPush.contains('budgets')) {
        await _syncBudgets(userId, pushSince, pushOnly: true);
      }
      if (tablesToPush.contains('recurring_rules')) {
        await _syncRecurring(userId, pushSince, pushOnly: true, throwOnPushError: true);
      }
      if (tablesToPush.contains('balance_snapshots')) {
        await _syncBalanceSnapshots(userId, pushSince, pushOnly: true);
      }
      if (tablesToPush.contains('asset_prices')) {
        await _syncAssetPrices(userId, pushSince, pushOnly: true);
      }
      if (tablesToPush.contains('transactions')) {
        await _syncTransactions(userId, pushSince, pushOnly: true);
      }
      if (tablesToPush.contains('credit_card_installments')) {
        await _syncCreditCardInstallments(userId, pushSince, pushOnly: true);
      }
      if (tablesToPush.contains('investment_lots')) {
        await _syncInvestmentLots(userId, pushSince, pushOnly: true);
      }
      if (tablesToPush.contains('investment_incomes')) {
        await _syncInvestmentIncomes(userId, pushSince, pushOnly: true);
      }
      if (tablesToPush.contains('tax_deductions')) {
        await _syncTaxDeductions(userId, pushSince, pushOnly: true);
      }
      if (tablesToPush.contains('foreign_remittances')) {
        await _syncForeignRemittances(userId, pushSince, pushOnly: true);
      }
      if (tablesToPush.contains('investment_sales')) {
        await _syncInvestmentSales(userId, pushSince, pushOnly: true);
      }
      pushSucceeded = true;
    } catch (e) {
      // Re-queue failed tables and keep _lastPushAt unchanged so edits are never silently lost
      _pendingPushTables.addAll(tablesToPush);
      debugPrint('[Sync] Silent push error (re-queued ${tablesToPush.length} tables): $e');
    } finally {
      if (pushSucceeded) {
        _lastPushAt = DateTime.now();
      }
      _endSyncLock();
      _setState(state.copyWith(isBackgroundSyncing: false));
    }
  }

  /// ดึงข้อมูลอัปเดตเมื่อกลับมาเปิดหน้าจอแอปหลังพักไปเกิน 3 นาที (ทำแบบเงียบๆ)
  Future<void> syncOnAppResumed() async {
    final now = DateTime.now();
    if (_lastResumeSyncTime != null && now.difference(_lastResumeSyncTime!) < const Duration(minutes: 3)) {
      return;
    }
    _lastResumeSyncTime = now;
    if (_auth.isLoggedIn && !_isPerformingSync && state.status != SyncStatus.syncing) {
      final p = await SharedPreferences.getInstance();
      if (!(p.getBool(_prefQuickStartupSyncEnabled) ?? true)) return;
      debugPrint('[Sync] App resumed -> Triggering silent delta sync...');
      await quickStartupSync(silent: true);
    }
  }

  /// ซิงค์ด่วนเมื่อเปิดแอป (Quick Startup Sync)
  /// ซิงค์เฉพาะรายการที่มีการเปลี่ยนแปลงล่าสุด (Delta) และสั่งรีเฟรชหน้าจอเฉพาะเมื่อมีข้อมูลใหม่จริง
  Future<void> quickStartupSync({bool silent = true}) async {
    if (!_auth.isLoggedIn) return;
    if (state.status == SyncStatus.syncing || _isPerformingSync) return;

    final userId = _auth.currentUser!.id;
    final lastSync = state.lastSyncAt;

    if (lastSync == null) {
      await syncAll(forceFullSync: true);
      return;
    }

    _beginSyncLock();
    state = silent
        ? state.copyWith(isBackgroundSyncing: true, clearError: true)
        : state.copyWith(status: SyncStatus.syncing, isBackgroundSyncing: false, clearError: true);

    int pulledRows = 0;
    int repairedRows = 0;
    int dedupedRows = 0;
    int postedRecurring = 0;
    bool didAutoForcePull = false;
    int? cloudTotalTx;

    try {
      // Check whether another device performed a Force Push since our last applied reset
      try {
        final prefs = await SharedPreferences.getInstance();
        final localDeviceId = await _getOrCreateDeviceId();
        final localAppliedIso = prefs.getString(_prefLastAppliedForcePushAt);
        final localAppliedAt = localAppliedIso != null ? DateTime.tryParse(localAppliedIso) : null;
        final devState = await _supabase
            .from('sync_device_state')
            .select('active_device_id, force_push_at, total_transactions')
            .eq('user_id', userId)
            .maybeSingle();
        if (devState != null) {
          cloudTotalTx = (devState['total_transactions'] as num?)?.toInt();
        }
        if (devState != null && devState['force_push_at'] != null) {
          final cloudForcePushAt = DateTime.tryParse(devState['force_push_at'] as String);
          final cloudDeviceId = devState['active_device_id'] as String?;
          if (shouldAutoForcePullOnCloudReset(
            cloudForcePushAt: cloudForcePushAt,
            localAppliedForcePushAt: localAppliedAt,
            cloudDeviceId: cloudDeviceId,
            localDeviceId: localDeviceId,
          )) {
            debugPrint('[Sync] Detected cloud Force Push from another device -> running safe auto Force Pull');
            final ok = await _performForcePullCloudToLocal(
              userId,
              createSafetyBackup: true,
              cloudForcePushAt: cloudForcePushAt,
            );
            if (ok) {
              didAutoForcePull = true;
            }
            return;
          }
        }
      } catch (_) {}

      // Purge any legacy historical settle transactions locally
      await _db.creditCardDao.purgeHistoricalSettlements();

      // Delta sync across all 21 SQLite tables in 5 dependency-ordered parallel tiers (lightweight, non-blocking)
      _isWritingFromSync = true;
      try {
        pulledRows += await _runTieredSync(userId, lastSync);

        // Zero-extra-request safety check: if cloud device state reports a different
        // transaction count than local DB, reconcile missing older transactions automatically.
        final localTxCountNow = await (_db.selectOnly(_db.transactions)..addColumns([_db.transactions.id.count()]))
                .map((row) => row.read(_db.transactions.id.count()))
                .getSingle() ??
            0;
        if (cloudTotalTx != null && cloudTotalTx > 0 && cloudTotalTx != localTxCountNow) {
          debugPrint(
            '[Sync] Transaction count mismatch (local=$localTxCountNow, cloud=$cloudTotalTx) '
            '-> running manifest reconciliation...',
          );
          final rec = await _reconcileTransactionsWithCloud(userId);
          pulledRows += rec.pulled;
          if (rec.pulled > 0) {
            // Pull assets first so investment lots referencing newly reconciled transactions are never skipped
            pulledRows += await _syncAssets(userId, null, pullOnly: true);
            pulledRows += await _syncInvestmentLots(userId, null, pullOnly: true);
            pulledRows += await _syncInvestmentSales(userId, null, pullOnly: true);
          }
        }
      } finally {
        _isWritingFromSync = false;
      }

      // Repair erroneous recurring auto-posts and push soft-deletes to Supabase
      final repairedTxIds = await _db.recurringTransactionsDao.repairErroneousAutoPostsAndAlignDates();
      repairedRows = repairedTxIds.length;
      if (_auth.isLoggedIn) {
        if (repairedTxIds.isNotEmpty) {
          const chunkSize = 150;
          for (var i = 0; i < repairedTxIds.length; i += chunkSize) {
            final chunk = repairedTxIds.sublist(i, math.min(i + chunkSize, repairedTxIds.length));
            try {
              await _supabase
                  .from('transactions')
                  .update({
                    'deleted_at': DateTime.now().toUtc().toIso8601String(),
                    'updated_at': DateTime.now().toUtc().toIso8601String(),
                  })
                  .eq('user_id', userId)
                  .inFilter('id', chunk);
            } catch (_) {}
          }
        }
        try {
          // If any legitimate recurring transactions were restored, push their un-deleted state to Supabase
          final restoredTxs = await (_db.select(_db.transactions)
                ..where((t) =>
                    t.deletedAt.isNull() &
                    t.updatedAt.isBiggerThanValue(DateTime.now().subtract(const Duration(minutes: 5))) &
                    (t.tag.contains('recurring_auto') |
                     t.tag.contains('recurring_manual_confirmed'))))
              .get();
          if (restoredTxs.isNotEmpty) {
            final payload = restoredTxs.map((tx) => _txToJson(tx, userId)).toList();
            await _upsertTransactionsPayload(payload);
          }
          await _syncRecurring(userId, null, pushOnly: true);
        } catch (_) {}
      }

      // Auto-clean duplicates after pull to guarantee zero duplicate rows locally and on cloud
      final dupTxIds = await _db.transactionsDao.deduplicateTransactions();
      dedupedRows = dupTxIds.length;
      if (dupTxIds.isNotEmpty && _auth.isLoggedIn) {
        const chunkSize = 150;
        for (var i = 0; i < dupTxIds.length; i += chunkSize) {
          final chunk = dupTxIds.sublist(i, math.min(i + chunkSize, dupTxIds.length));
          try {
            await _supabase.from('transactions').delete().eq('user_id', userId).inFilter('id', chunk);
          } catch (_) {}
        }
      }

      // Process due recurring rules after sync
      try {
        postedRecurring = await _db.recurringTransactionsDao.processDueRules();
      } catch (_) {}

      // Self-heal any orphaned buy lots / sell sales, deduplicate, and reconcile lot states
      repairedRows += await _healAndReconcileInvestmentsAfterSync(
        userId,
        pushFixesToCloud: true,
      );

      // Record automatic Time Machine checkpoint in the background (>= 6h / cross-day)
      unawaited(TimeMachineService.maybeAutoCheckpoint(
        db: _db,
        supabase: _auth.isLoggedIn ? _supabase : null,
        userId: _auth.currentUser?.id,
        deviceName: _getDeviceDisplayName(),
      ));

      final now = DateTime.now();
      _lastPushAt = now;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefLastSync, now.toIso8601String());

      final txCount = await (_db.selectOnly(_db.transactions)..addColumns([_db.transactions.id.count()]))
              .map((row) => row.read(_db.transactions.id.count()))
              .getSingle() ??
          0;

      if (pulledRows > 0 ||
          repairedRows > 0 ||
          dedupedRows > 0 ||
          postedRecurring > 0 ||
          (cloudTotalTx != null && cloudTotalTx != txCount)) {
        try {
          final deviceId = await _getOrCreateDeviceId();
          await _supabase.from('sync_device_state').upsert({
            'user_id': userId,
            'active_device_id': deviceId,
            'active_device_name': _getDeviceDisplayName(),
            'total_transactions': txCount,
            'updated_at': now.toUtc().toIso8601String(),
          });
        } catch (_) {}
      }

      _setState(state.copyWith(
        status: SyncStatus.idle,
        isBackgroundSyncing: false,
        lastSyncAt: now,
        masterDeviceName: _getDeviceDisplayName(),
        totalSynced: txCount,
      ));
      debugPrint('[Sync] Quick startup sync completed (pulled=$pulledRows, repaired=$repairedRows, deduped=$dedupedRows, posted=$postedRecurring) at $now.');
    } catch (e) {
      debugPrint('[Sync] Quick startup sync error: $e');
      _setState(state.copyWith(status: SyncStatus.idle, isBackgroundSyncing: false));
    } finally {
      _endSyncLock();
      if (state.isBackgroundSyncing) {
        _setState(state.copyWith(isBackgroundSyncing: false));
      }
      if (shouldNotifyUiAfterSync(
        pulledRows: pulledRows,
        repairedRows: repairedRows,
        dedupedRows: dedupedRows,
        postedRecurring: postedRecurring,
        didAutoForcePull: didAutoForcePull,
      )) {
        onSyncCompleted?.call();
      }
    }
  }

  /// ซิงค์แบบตรวจสอบและเติมรายการที่ตกหล่นจากทุกช่วงเวลา (Safe Manifest Reconciliation)
  /// เทียบรายการทั้งหมดระหว่างเครื่องกับคลาวด์โดยยึดฝั่งที่ใหม่กว่าและไม่ทับข้อมูลที่เพิ่งแก้
  Future<({int pushed, int pulled, int repaired})> reconcileAndSyncAll({bool silent = false}) async {
    if (!_auth.isLoggedIn) {
      if (!silent) {
        _setState(state.copyWith(status: SyncStatus.error, errorMessage: 'กรุณาเข้าสู่ระบบคลาวด์ก่อนซิงค์'));
      }
      return (pushed: 0, pulled: 0, repaired: 0);
    }
    final ready = await _waitForActiveSyncIfNeeded();
    if (!ready) {
      return (pushed: 0, pulled: 0, repaired: 0);
    }

    final userId = _auth.currentUser!.id;
    final lastSync = state.lastSyncAt;

    _beginSyncLock();
    state = silent
        ? state.copyWith(isBackgroundSyncing: true, clearError: true)
        : state.copyWith(status: SyncStatus.syncing, isBackgroundSyncing: false, clearError: true);

    int txPushed = 0;
    int totalPulled = 0;
    int totalRepaired = 0;
    int dedupedRows = 0;
    int postedRecurring = 0;
    bool didAutoForcePull = false;

    try {
      // Respect cloud Force Push marker if another device reset cloud vault
      try {
        final prefs = await SharedPreferences.getInstance();
        final localDeviceId = await _getOrCreateDeviceId();
        final localAppliedIso = prefs.getString(_prefLastAppliedForcePushAt);
        final localAppliedAt = localAppliedIso != null ? DateTime.tryParse(localAppliedIso) : null;
        final devState = await _supabase
            .from('sync_device_state')
            .select('active_device_id, force_push_at')
            .eq('user_id', userId)
            .maybeSingle();
        if (devState != null && devState['force_push_at'] != null) {
          final cloudForcePushAt = DateTime.tryParse(devState['force_push_at'] as String);
          final cloudDeviceId = devState['active_device_id'] as String?;
          if (shouldAutoForcePullOnCloudReset(
            cloudForcePushAt: cloudForcePushAt,
            localAppliedForcePushAt: localAppliedAt,
            cloudDeviceId: cloudDeviceId,
            localDeviceId: localDeviceId,
          )) {
            final ok = await _performForcePullCloudToLocal(
              userId,
              createSafetyBackup: true,
              cloudForcePushAt: cloudForcePushAt,
            );
            if (ok) {
              didAutoForcePull = true;
              final txCount = await (_db.selectOnly(_db.transactions)..addColumns([_db.transactions.id.count()]))
                      .map((row) => row.read(_db.transactions.id.count()))
                      .getSingle() ??
                  0;
              return (pushed: 0, pulled: txCount, repaired: 0);
            }
          }
        }
      } catch (_) {}

      await _db.creditCardDao.purgeHistoricalSettlements();

      _isWritingFromSync = true;
      try {
        final tierRes = await _runTieredSyncWithStats(
          userId,
          lastSync,
          fullSafePull: true,
          reconcileTransactions: true,
        );
        txPushed = tierRes.txPushed;
        totalPulled = tierRes.pulled;
      } finally {
        _isWritingFromSync = false;
      }

      // Clean recurring posts & duplicates
      final repairedTxIds = await _db.recurringTransactionsDao.repairErroneousAutoPostsAndAlignDates();
      totalRepaired += repairedTxIds.length;
      if (repairedTxIds.isNotEmpty && _auth.isLoggedIn) {
        const chunkSize = 150;
        for (var i = 0; i < repairedTxIds.length; i += chunkSize) {
          final chunk = repairedTxIds.sublist(i, math.min(i + chunkSize, repairedTxIds.length));
          try {
            await _supabase
                .from('transactions')
                .update({
                  'deleted_at': DateTime.now().toUtc().toIso8601String(),
                  'updated_at': DateTime.now().toUtc().toIso8601String(),
                })
                .eq('user_id', userId)
                .inFilter('id', chunk);
          } catch (_) {}
        }
      }
      try {
        final restoredTxs = await (_db.select(_db.transactions)
              ..where((t) =>
                  t.deletedAt.isNull() &
                  t.updatedAt.isBiggerThanValue(DateTime.now().subtract(const Duration(minutes: 5))) &
                  (t.tag.contains('recurring_auto') |
                      t.tag.contains('recurring_manual_confirmed'))))
            .get();
        if (restoredTxs.isNotEmpty) {
          final payload = restoredTxs.map((tx) => _txToJson(tx, userId)).toList();
          await _upsertTransactionsPayload(payload);
        }
        await _syncRecurring(userId, null, pushOnly: true);
      } catch (_) {}

      final dupTxIds = await _db.transactionsDao.deduplicateTransactions();
      dedupedRows = dupTxIds.length;
      if (dupTxIds.isNotEmpty && _auth.isLoggedIn) {
        const chunkSize = 150;
        for (var i = 0; i < dupTxIds.length; i += chunkSize) {
          final chunk = dupTxIds.sublist(i, math.min(i + chunkSize, dupTxIds.length));
          try {
            await _supabase.from('transactions').delete().eq('user_id', userId).inFilter('id', chunk);
          } catch (_) {}
        }
      }

      try {
        postedRecurring = await _db.recurringTransactionsDao.processDueRules();
      } catch (_) {}

      totalRepaired += await _healAndReconcileInvestmentsAfterSync(
        userId,
        pushFixesToCloud: true,
      );

      unawaited(TimeMachineService.maybeAutoCheckpoint(
        db: _db,
        supabase: _auth.isLoggedIn ? _supabase : null,
        userId: _auth.currentUser?.id,
        deviceName: _getDeviceDisplayName(),
      ));

      final now = DateTime.now();
      _lastPushAt = now;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefLastSync, now.toIso8601String());

      final txCount = await (_db.selectOnly(_db.transactions)..addColumns([_db.transactions.id.count()]))
              .map((row) => row.read(_db.transactions.id.count()))
              .getSingle() ??
          0;

      try {
        final deviceId = await _getOrCreateDeviceId();
        await _supabase.from('sync_device_state').upsert({
          'user_id': userId,
          'active_device_id': deviceId,
          'active_device_name': _getDeviceDisplayName(),
          'total_transactions': txCount,
          'updated_at': now.toUtc().toIso8601String(),
        });
      } catch (_) {}

      _setState(state.copyWith(
        status: SyncStatus.idle,
        isBackgroundSyncing: false,
        lastSyncAt: now,
        masterDeviceName: _getDeviceDisplayName(),
        totalSynced: txCount,
      ));

      debugPrint(
        '[Sync] Reconcile sync complete (txPushed=$txPushed, pulled=$totalPulled, '
        'repaired=$totalRepaired, deduped=$dedupedRows, posted=$postedRecurring).',
      );
      return (pushed: txPushed, pulled: totalPulled, repaired: totalRepaired);
    } catch (e, stack) {
      debugPrint('[Sync] Reconcile sync error: $e\n$stack');
      _setState(state.copyWith(
        status: SyncStatus.error,
        isBackgroundSyncing: false,
        errorMessage: e.toString(),
      ));
      return (pushed: txPushed, pulled: totalPulled, repaired: totalRepaired);
    } finally {
      _endSyncLock();
      if (state.isBackgroundSyncing) {
        _setState(state.copyWith(isBackgroundSyncing: false));
      }
      if (txPushed > 0 ||
          shouldNotifyUiAfterSync(
            pulledRows: totalPulled,
            repairedRows: totalRepaired,
            dedupedRows: dedupedRows,
            postedRecurring: postedRecurring,
            didAutoForcePull: didAutoForcePull,
          )) {
        onSyncCompleted?.call();
      }
    }
  }

  // ─── Clean Duplicates (Deduplicate) ─────────────────────────────────────────

  /// ค้นหาและล้างรายการที่ซ้ำกันออกจากทั้งเครื่องและ Supabase
  Future<int> cleanDuplicates() async {
    if (state.status == SyncStatus.syncing || _isPerformingSync) return 0;
    _beginSyncLock();
    _setState(state.copyWith(status: SyncStatus.syncing, clearError: true));

    try {
      final repairedIds = await _db.recurringTransactionsDao.repairErroneousAutoPostsAndAlignDates();
      if (_auth.isLoggedIn) {
        final userId = _auth.currentUser!.id;
        if (repairedIds.isNotEmpty) {
          const chunkSize = 150;
          for (var i = 0; i < repairedIds.length; i += chunkSize) {
            final chunk = repairedIds.sublist(i, math.min(i + chunkSize, repairedIds.length));
            try {
              await _supabase
                  .from('transactions')
                  .update({
                    'deleted_at': DateTime.now().toUtc().toIso8601String(),
                    'updated_at': DateTime.now().toUtc().toIso8601String(),
                  })
                  .eq('user_id', userId)
                  .inFilter('id', chunk);
            } catch (_) {}
          }
        }
        try {
          // If any legitimate recurring transactions were restored, push their un-deleted state to Supabase
          final restoredTxs = await (_db.select(_db.transactions)
                ..where((t) =>
                    t.deletedAt.isNull() &
                    t.updatedAt.isBiggerThanValue(DateTime.now().subtract(const Duration(minutes: 5))) &
                    (t.tag.contains('recurring_auto') |
                     t.tag.contains('recurring_manual_confirmed'))))
              .get();
          if (restoredTxs.isNotEmpty) {
            final payload = restoredTxs.map((tx) => _txToJson(tx, userId)).toList();
            await _upsertTransactionsPayload(payload);
          }
          await _syncRecurring(userId, null, pushOnly: true);
        } catch (_) {}
      }

      final deletedIds = await _db.transactionsDao.deduplicateTransactions();
      debugPrint('[Sync] Deduplicated locally: ${deletedIds.length} duplicate items removed.');

      if (deletedIds.isNotEmpty && _auth.isLoggedIn) {
        final userId = _auth.currentUser!.id;
        const chunkSize = 150;
        for (var i = 0; i < deletedIds.length; i += chunkSize) {
          final chunk = deletedIds.sublist(i, math.min(i + chunkSize, deletedIds.length));
          try {
            await _supabase.from('transactions').delete().eq('user_id', userId).inFilter('id', chunk);
          } catch (_) {}
        }
        debugPrint('[Sync] Cleaned ${deletedIds.length} duplicate rows from Supabase.');
      }

      // Record automatic Time Machine checkpoint in the background (>= 6h / cross-day)
      unawaited(TimeMachineService.maybeAutoCheckpoint(
        db: _db,
        supabase: _auth.isLoggedIn ? _supabase : null,
        userId: _auth.currentUser?.id,
        deviceName: _getDeviceDisplayName(),
      ));

      final now = DateTime.now();
      _lastPushAt = now;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefLastSync, now.toIso8601String());

      final txCount = await (_db.selectOnly(_db.transactions)..addColumns([_db.transactions.id.count()]))
          .map((row) => row.read(_db.transactions.id.count()))
          .getSingle();

      // บันทึกสถานะว่าเครื่องนี้ได้จัดระเบียบข้อมูลเรียบร้อยแล้ว (เฉพาะเมื่อล็อกอินอยู่)
      final deviceId = await _getOrCreateDeviceId();
      final devName = _getDeviceDisplayName();
      final currentUid = _auth.currentUser?.id;
      if (_auth.isLoggedIn && currentUid != null) {
        try {
          await _supabase.from('sync_device_state').upsert({
            'user_id': currentUid,
            'active_device_id': deviceId,
            'active_device_name': devName,
            'total_transactions': txCount ?? 0,
            'updated_at': now.toIso8601String(),
          });
        } catch (_) {}
      }

      _setState(state.copyWith(
        status: SyncStatus.idle,
        clearError: true,
        lastSyncAt: now,
        masterDeviceName: devName,
        totalSynced: txCount ?? 0,
      ));
      return deletedIds.length;
    } catch (e) {
      debugPrint('[Sync] Error cleaning duplicates: $e');
      _setState(state.copyWith(status: SyncStatus.error, errorMessage: e.toString()));
      return 0;
    } finally {
      _endSyncLock();
      onSyncCompleted?.call();
    }
  }

  /// เขียนทับคลาวด์ด้วยข้อมูลเครื่องนี้ 100% (Force Push Local to Cloud)
  /// ลบข้อมูลธุรกรรมเก่าบน Supabase และส่งข้อมูลสะอาดจากเครื่องขึ้นไปแทนที่ครบทุกตาราง
  Future<bool> forcePushLocalToCloud() async {
    if (!_auth.isLoggedIn) {
      _setState(state.copyWith(status: SyncStatus.error, errorMessage: 'กรุณาเข้าสู่ระบบคลาวด์ก่อนดำเนินการ'));
      return false;
    }
    final ready = await _waitForActiveSyncIfNeeded();
    if (!ready) {
      _setState(state.copyWith(errorMessage: 'ระบบกำลังซิงค์ข้อมูลอยู่ กรุณารอสักครู่แล้วลองใหม่'));
      return false;
    }

    final userId = _auth.currentUser!.id;
    _beginSyncLock();
    _setState(state.copyWith(status: SyncStatus.syncing, clearError: true, missingCloudTables: const []));

    try {
      // Purge any legacy historical settle transactions before push
      await _db.creditCardDao.purgeHistoricalSettlements();
      try {
        await _supabase.from('transactions').delete().eq('user_id', userId).eq('tag', 'historical_settle');
      } catch (_) {}

      // 0. Push Cloud Master Snapshot (all 25 SQLite tables + Lumi media)
      await _pushMasterSnapshot(userId);

      // Safe Upsert-then-Prune: upload ALL local rows first so mid-upload network failures
      // never leave cloud tables wiped empty. Stale cloud rows are pruned only after upload succeeds.
      final missingTables = <String>{};

      // 1. Push Tiers 1 & 2 (master & settings tables, Push-Only)
      await Future.wait([
        _syncAccounts(userId, null, pushOnly: true),
        _syncCategories(userId, null, pushOnly: true),
        _syncInvestmentPortfolios(userId, null, pushOnly: true, missingCloudTables: missingTables),
        _syncFxRates(userId, null, pushOnly: true, missingCloudTables: missingTables),
        _syncInsurance(userId, null, pushOnly: true),
        _syncProjects(userId, null, pushOnly: true),
        _syncTaxResidencyRecords(userId, null, pushOnly: true, missingCloudTables: missingTables),
        _syncFinancialHealthSettings(userId, null, pushOnly: true, missingCloudTables: missingTables),
      ]);
      await Future.wait([
        _syncLiabilities(userId, null, pushOnly: true),
        _syncAssets(userId, null, pushOnly: true),
        _syncBudgets(userId, null, pushOnly: true),
        _syncRecurring(
          userId,
          null,
          pushOnly: true,
          activeOnly: true,
          pruneStaleCloudRows: true,
          throwOnPushError: true,
        ),
        _syncBalanceSnapshots(userId, null, pushOnly: true, missingCloudTables: missingTables),
      ]);

      // 3. Push clean transactions (including any soft-deleted buy/sell tx still referenced by active holdings) + asset prices
      final requiredTxIds = <String>{};
      final activeLots = await (_db.select(_db.investmentLots)..where((l) => l.deletedAt.isNull())).get();
      for (final l in activeLots) {
        requiredTxIds.add(l.buyTransactionId);
      }
      final activeSales = await (_db.select(_db.investmentSales)..where((s) => s.deletedAt.isNull())).get();
      for (final s in activeSales) {
        requiredTxIds.add(s.sellTransactionId);
      }
      final activeIncomes = await (_db.select(_db.investmentIncomes)..where((i) => i.deletedAt.isNull())).get();
      for (final inc in activeIncomes) {
        requiredTxIds.add(inc.transactionId);
      }
      final activeRemittances = await (_db.select(_db.foreignRemittances)..where((f) => f.deletedAt.isNull())).get();
      for (final r in activeRemittances) {
        requiredTxIds.add(r.remittanceTransactionId);
      }
      final activeInstallments =
          await (_db.select(_db.creditCardInstallments)..where((c) => c.deletedAt.isNull())).get();
      for (final inst in activeInstallments) {
        requiredTxIds.add(inst.transactionId);
      }

      final allLocalTx = await _db.select(_db.transactions).get();
      final localTx = selectForcePushTransactions(allLocalTx, requiredTxIds);
      const chunkSize = 200;
      for (var i = 0; i < localTx.length; i += chunkSize) {
        final chunk = localTx.sublist(i, math.min(i + chunkSize, localTx.length));
        final payload = chunk.map((tx) => _txToJson(tx, userId)).toList();
        await _upsertTransactionsPayload(payload);
      }
      await _syncAssetPrices(userId, null, pushOnly: true, missingCloudTables: missingTables);

      // 4. Push Tiers 4 & 5 (transaction-dependent records)
      await Future.wait([
        _syncCreditCardInstallments(userId, null, pushOnly: true, missingCloudTables: missingTables),
        _syncInvestmentLots(userId, null, pushOnly: true, missingCloudTables: missingTables),
        _syncInvestmentIncomes(userId, null, pushOnly: true, missingCloudTables: missingTables),
        _syncTaxDeductions(userId, null, pushOnly: true, missingCloudTables: missingTables),
        _syncForeignRemittances(userId, null, pushOnly: true, missingCloudTables: missingTables),
      ]);
      await _syncInvestmentSales(userId, null, pushOnly: true, missingCloudTables: missingTables);

      // 4.5 Safe Upsert-Then-Prune: remove only stale cloud rows NOT present in local (child-to-parent)
      final keptIdsByTable = <String, Set<String>>{
        'investment_sales': (await _db.select(_db.investmentSales).get()).map((r) => r.id).toSet(),
        'investment_lots': (await _db.select(_db.investmentLots).get()).map((r) => r.id).toSet(),
        'investment_incomes': (await _db.select(_db.investmentIncomes).get()).map((r) => r.id).toSet(),
        'foreign_remittances': (await _db.select(_db.foreignRemittances).get()).map((r) => r.id).toSet(),
        'tax_deductions': (await _db.select(_db.taxDeductions).get()).map((r) => r.id).toSet(),
        'credit_card_installments':
            (await _db.select(_db.creditCardInstallments).get()).map((r) => r.id).toSet(),
        'asset_prices': (await _db.select(_db.assetPrices).get()).map((r) => r.id).toSet(),
        'balance_snapshots': (await _db.select(_db.balanceSnapshots).get()).map((r) => r.id).toSet(),
        'transactions': localTx.map((t) => t.id).toSet(),
      };
      for (final tbl in forcePushResetTables) {
        if (missingTables.contains(tbl)) continue;
        final keptIds = keptIdsByTable[tbl];
        if (keptIds != null) {
          await _pruneStaleCloudRows(tbl, userId, keptIds);
        }
      }

      // 5. Record active device & force_push_at timestamp on Supabase
      final deviceId = await _getOrCreateDeviceId();
      final devName = _getDeviceDisplayName();
      final forcePushTime = DateTime.now().toUtc();
      final forcePushIso = forcePushTime.toIso8601String();
      try {
        await _supabase.from('sync_device_state').upsert({
          'user_id': userId,
          'active_device_id': deviceId,
          'active_device_name': devName,
          'total_transactions': localTx.length,
          'updated_at': forcePushIso,
          'force_push_at': forcePushIso,
        });
      } catch (_) {
        try {
          await _supabase.from('sync_device_state').upsert({
            'user_id': userId,
            'active_device_id': deviceId,
            'active_device_name': devName,
            'total_transactions': localTx.length,
            'updated_at': forcePushIso,
          });
        } catch (_) {}
      }

      // Record automatic Time Machine checkpoint in the background (>= 6h / cross-day)
      unawaited(TimeMachineService.maybeAutoCheckpoint(
        db: _db,
        supabase: _auth.isLoggedIn ? _supabase : null,
        userId: _auth.currentUser?.id,
        deviceName: _getDeviceDisplayName(),
      ));

      final now = DateTime.now();
      _lastPushAt = now;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefLastSync, now.toIso8601String());
      await prefs.setString(_prefLastAppliedForcePushAt, forcePushIso);
      await prefs.remove(_prefForcePushNext);

      final sortedMissing = missingTables.toList()..sort();
      _setState(state.copyWith(
        status: SyncStatus.idle,
        clearError: true,
        lastSyncAt: now,
        masterDeviceName: devName,
        totalSynced: localTx.length,
        missingCloudTables: sortedMissing,
      ));
      if (sortedMissing.isNotEmpty) {
        debugPrint(
          '[Sync] Force Push completed with ${sortedMissing.length} missing cloud tables '
          '(protected in Master Snapshot): ${sortedMissing.join(', ')}',
        );
      } else {
        debugPrint('[Sync] Force Push complete: ${localTx.length} transactions uploaded across 22 sources.');
      }
      return true;
    } catch (e) {
      debugPrint('[Sync] Error force pushing to cloud: $e');
      _setState(state.copyWith(status: SyncStatus.error, errorMessage: e.toString()));
      return false;
    } finally {
      _endSyncLock();
      onSyncCompleted?.call();
    }
  }

  /// ดึงข้อมูลทั้งหมดจากคลาวด์มาเขียนทับเครื่องนี้ 100% (Force Pull Cloud to Local)
  /// สร้าง Safety Backup ในเครื่องให้อัตโนมัติก่อนล้างข้อมูลเก่า และไม่ลบหากคลาวด์ยังไม่มีข้อมูล
  Future<bool> forcePullCloudToLocal({bool createSafetyBackup = true}) async {
    if (!_auth.isLoggedIn) {
      _setState(state.copyWith(status: SyncStatus.error, errorMessage: 'กรุณาเข้าสู่ระบบคลาวด์ก่อนดำเนินการ'));
      return false;
    }
    final ready = await _waitForActiveSyncIfNeeded();
    if (!ready) {
      _setState(state.copyWith(errorMessage: 'ระบบกำลังซิงค์ข้อมูลอยู่ กรุณารอสักครู่แล้วลองใหม่'));
      return false;
    }

    final userId = _auth.currentUser!.id;
    _beginSyncLock();
    _setState(state.copyWith(status: SyncStatus.syncing, clearError: true, missingCloudTables: const []));

    try {
      return await _performForcePullCloudToLocal(userId, createSafetyBackup: createSafetyBackup);
    } catch (e) {
      debugPrint('[Sync] Error force pulling from cloud: $e');
      _setState(state.copyWith(status: SyncStatus.error, errorMessage: e.toString()));
      return false;
    } finally {
      _endSyncLock();
      if (mounted && state.isBackgroundSyncing) {
        _setState(state.copyWith(isBackgroundSyncing: false));
      }
      onSyncCompleted?.call();
    }
  }

  Future<bool> _performForcePullCloudToLocal(
    String userId, {
    required bool createSafetyBackup,
    DateTime? cloudForcePushAt,
  }) async {
    // Safety guard: check whether cloud actually has user data before wiping local DB
    bool hasCloudData = false;
    DateTime? resolvedForcePushAt = cloudForcePushAt;
    try {
      final accSample = await _supabase.from('accounts').select('id').eq('user_id', userId).limit(1) as List<dynamic>;
      final txSample = await _supabase.from('transactions').select('id').eq('user_id', userId).limit(1) as List<dynamic>;
      final catSample = await _supabase.from('categories').select('id').eq('user_id', userId).limit(1) as List<dynamic>;
      hasCloudData = accSample.isNotEmpty || txSample.isNotEmpty || catSample.isNotEmpty;
    } catch (e) {
      debugPrint('[Sync] Cloud reachability check failed before Force Pull: $e');
      _setState(state.copyWith(
        status: SyncStatus.error,
        errorMessage: 'ไม่สามารถตรวจสอบข้อมูลบนคลาวด์ได้ (ยกเลิกเพื่อความปลอดภัย)',
      ));
      return false;
    }

    if (!hasCloudData) {
      _setState(state.copyWith(
        status: SyncStatus.error,
        errorMessage: 'ไม่พบข้อมูลบนคลาวด์ จึงยกเลิกการล้างข้อมูลในเครื่อง',
      ));
      return false;
    }

    if (resolvedForcePushAt == null) {
      try {
        final devState = await _supabase
            .from('sync_device_state')
            .select('force_push_at')
            .eq('user_id', userId)
            .maybeSingle();
        if (devState != null && devState['force_push_at'] != null) {
          resolvedForcePushAt = DateTime.tryParse(devState['force_push_at'] as String);
        }
      } catch (_) {}
    }

    // Auto-create local safety backup before overwriting
    if (createSafetyBackup && !kIsWeb) {
      await BackupRestoreService(db: _db).createSafetyBackupSnapshot();
    }

    // Clear local tables in strict child-to-parent order & pull 100% from cloud
    final missingTables = <String>{};
    final missingColumns = <String>{};
    _isWritingFromSync = true;
    try {
      await _db.transaction(() async {
        await _db.delete(_db.investmentSales).go();
        await _db.delete(_db.investmentLots).go();
        await _db.delete(_db.investmentIncomes).go();
        await _db.delete(_db.foreignRemittances).go();
        await _db.delete(_db.taxDeductions).go();
        await _db.delete(_db.creditCardInstallments).go();
        await _db.delete(_db.assetPrices).go();
        await _db.delete(_db.balanceSnapshots).go();
        await _db.delete(_db.transactions).go();
        await _db.delete(_db.recurringRules).go();
        await _db.delete(_db.budgets).go();
        await _db.delete(_db.assets).go();
        await _db.delete(_db.investmentPortfolios).go();
        await _db.delete(_db.projects).go();
        await _db.delete(_db.liabilities).go();
        await _db.delete(_db.insurancePolicies).go();
        await _db.delete(_db.fxRates).go();
        await _db.delete(_db.taxResidencyRecords).go();
        await _db.delete(_db.financialHealthSettings).go();
        // Break self-referential category hierarchy before clearing categories
        await _db.update(_db.categories).write(const CategoriesCompanion(parentId: Value(null)));
        await _db.delete(_db.categories).go();
        await _db.delete(_db.accounts).go();
      });

      // Pull 100% of cloud data across all 5 parallel tiers
      await _runTieredSync(
        userId,
        null,
        pullOnly: true,
        missingCloudTables: missingTables,
        missingCloudColumns: missingColumns,
      );

      // Fallback: if any Supabase Phase 2 / optional tables or columns (accounts.icon, assets.portfolio_id, etc.)
      // do not exist yet on Supabase, or if metadata was omitted by cloud pull, restore & merge from the
      // compressed Cloud Master Snapshot so icons, investment portfolios & lots are never lost.
      final needsSnapshotMetadataCheck = missingTables.isNotEmpty ||
          missingColumns.isNotEmpty ||
          await _hasUnpopulatedSyncMetadata();
      if (needsSnapshotMetadataCheck) {
        debugPrint(
          '[Sync] Checking Cloud Master Snapshot on Force Pull '
          '(missingTables=${missingTables.join(',')}, missingColumns=${missingColumns.join(',')})...',
        );
        await _repairMissingMetadataFromMasterSnapshot(
          userId,
          missingTables: missingTables,
          missingColumns: missingColumns,
          mergeMetadataFields: true,
        );
      }

      try {
        await _db.transactionsDao.deduplicateTransactions();
      } catch (_) {}
    } finally {
      _isWritingFromSync = false;
    }

    // Reconstruct/restore any buy lots / sell sales and reconcile lot states locally
    await _healAndReconcileInvestmentsAfterSync(
      userId,
      pushFixesToCloud: false,
    );

    final now = DateTime.now();
    _lastPushAt = now;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefLastSync, now.toIso8601String());
    if (resolvedForcePushAt != null) {
      await prefs.setString(_prefLastAppliedForcePushAt, resolvedForcePushAt.toUtc().toIso8601String());
    }
    await prefs.remove(_prefForcePushNext);
    await prefs.remove('dismissed_recurring_notification_ids');

    final txCount = await (_db.selectOnly(_db.transactions)..addColumns([_db.transactions.id.count()]))
        .map((row) => row.read(_db.transactions.id.count()))
        .getSingle();

    final sortedMissing = missingTables.toList()..sort();
    _setState(state.copyWith(
      status: SyncStatus.idle,
      isBackgroundSyncing: false,
      lastSyncAt: now,
      masterDeviceName: _getDeviceDisplayName(),
      totalSynced: txCount ?? 0,
      missingCloudTables: sortedMissing,
    ));
    return true;
  }

  Future<bool> _hasUnpopulatedSyncMetadata() async {
    try {
      final portfolios = await (_db.select(_db.investmentPortfolios)
            ..where((p) => p.deletedAt.isNull()))
          .get();
      if (portfolios.isEmpty) return true;

      final activeAccounts = await (_db.select(_db.accounts)
            ..where((a) => a.deletedAt.isNull()))
          .get();
      if (activeAccounts.any((a) => a.icon == null || a.icon!.isEmpty)) return true;

      final activeCategories = await (_db.select(_db.categories)
            ..where((c) => c.deletedAt.isNull()))
          .get();
      if (activeCategories.any((c) => c.icon == null || c.icon!.isEmpty)) return true;

      final activeAssets = await (_db.select(_db.assets)
            ..where((a) => a.deletedAt.isNull()))
          .get();
      if (activeAssets.any(
        (a) => (a.portfolioId == null || a.portfolioId!.isEmpty) || (a.icon == null || a.icon!.isEmpty),
      )) {
        return true;
      }

      // Check whether any active investment_buy: transaction is missing an active investment_lots row
      if (await _hasOrphanedBuyTransactions()) {
        return true;
      }

      // Check whether any active investment_sell: transaction is missing active investment_sales rows
      if (await _hasOrphanedSellTransactions()) {
        return true;
      }
    } catch (_) {}
    return false;
  }

  Future<int> _repairMissingMetadataFromMasterSnapshot(
    String userId, {
    Set<String> missingTables = const {},
    Set<String> missingColumns = const {},
    bool mergeMetadataFields = true,
  }) async {
    int restored = 0;
    try {
      final snapshotB64 = await _fetchMasterSnapshotBase64(userId);
      if (snapshotB64 != null && snapshotB64.isNotEmpty) {
        if (missingTables.isNotEmpty) {
          final sqlTables = missingTables.toSet();
          restored += await CloudVaultSnapshotHelper.unpackSelectedTablesFromCompressedBase64(
            snapshotB64,
            _db,
            sqlTables,
          );
        }
        if (mergeMetadataFields || missingColumns.isNotEmpty) {
          restored += await CloudVaultSnapshotHelper.mergeMissingMetadataFromCompressedBase64(
            snapshotB64,
            _db,
          );
        }
        debugPrint('[Sync] Master Snapshot repair restored $restored items.');
      }
    } catch (e) {
      debugPrint('[Sync] Master Snapshot repair note: $e');
    }
    return restored;
  }

  /// อัปโหลดฐานข้อมูล SQLite ทั้ง 25 ตาราง (บีบอัด GZip Base64) ขึ้นเป็น Master Snapshot
  Future<bool> _pushMasterSnapshot(String userId) async {
    try {
      final packResult = await CloudVaultSnapshotHelper.packDatabaseToCompressedBase64(_db);
      final devName = _getDeviceDisplayName();
      final now = DateTime.now();

      final txCount = await (_db.selectOnly(_db.transactions)..addColumns([_db.transactions.id.count()]))
          .map((row) => row.read(_db.transactions.id.count()))
          .getSingle() ?? 0;

      bool saved = false;
      // 1. ลองบันทึกลง cloud_vault_backup ก่อน
      try {
        await _supabase.from('cloud_vault_backup').upsert({
          'user_id': userId,
          'device_name': devName,
          'backup_data': packResult.base64Payload,
          'size_bytes': packResult.rawSizeBytes,
          'total_transactions': txCount,
          'updated_at': now.toIso8601String(),
        });
        saved = true;
        debugPrint('[Sync] Master snapshot saved to cloud_vault_backup (${packResult.compressedSizeBytes} bytes).');
      } catch (e) {
        debugPrint('[Sync] cloud_vault_backup upsert note: $e');
      }

      // 2. หากยังไม่มีตาราง cloud_vault_backup บน Supabase ให้บันทึกสำรองลง projects (fallback)
      if (!saved) {
        final baseRow = {
          'id': '__cloud_vault_master_backup__',
          'user_id': userId,
          'name': '__cloud_vault_master_backup__ | $devName | $txCount tx',
          'description': packResult.base64Payload,
          'start_date': now.toUtc().toIso8601String(),
          'end_date': now.toUtc().toIso8601String(),
          'created_at': now.toUtc().toIso8601String(),
          'updated_at': now.toUtc().toIso8601String(),
        };
        try {
          await _upsertUserScopedRows('projects', baseRow);
          saved = true;
          debugPrint('[Sync] Master snapshot saved to projects fallback (${packResult.compressedSizeBytes} bytes).');
        } catch (e) {
          final minimalRow = {
            'id': '__cloud_vault_master_backup__',
            'user_id': userId,
            'name': '__cloud_vault_master_backup__ | $devName | $txCount tx',
            'description': packResult.base64Payload,
            'updated_at': now.toUtc().toIso8601String(),
          };
          await _upsertUserScopedRows('projects', minimalRow);
          saved = true;
          debugPrint(
            '[Sync] Master snapshot saved to minimal projects fallback (${packResult.compressedSizeBytes} bytes) after $e',
          );
        }
      }
      return saved;
    } catch (e) {
      debugPrint('[Sync] Error in _pushMasterSnapshot: $e');
      return false;
    }
  }

  /// ดึง Base64 ของ Master Snapshot จากคลาวด์ (ลองจาก cloud_vault_backup ก่อน แล้วค่อย fallback ไปที่ projects)
  Future<String?> _fetchMasterSnapshotBase64(String userId) async {
    String? base64Payload;

    // 1. ลองดึงจาก cloud_vault_backup ก่อน
    try {
      final res = await _supabase
          .from('cloud_vault_backup')
          .select('backup_data')
          .eq('user_id', userId)
          .maybeSingle();
      if (res != null && res['backup_data'] != null) {
        base64Payload = res['backup_data'] as String;
      }
    } catch (e) {
      debugPrint('[Sync] cloud_vault_backup select note: $e');
    }

    // 2. ถ้าไม่พบ ลองดึงจาก projects fallback (__cloud_vault_master_backup__)
    if (base64Payload == null || base64Payload.isEmpty) {
      try {
        final res = await _supabase
            .from('projects')
            .select('description')
            .eq('user_id', userId)
            .eq('id', '__cloud_vault_master_backup__')
            .maybeSingle();
        if (res != null && res['description'] != null) {
          base64Payload = res['description'] as String;
        }
      } catch (e) {
        debugPrint('[Sync] projects fallback select note: $e');
      }
    }

    return base64Payload;
  }

  /// ดึงฐานข้อมูล Master Snapshot 25 ตารางจากคลาวด์มาเขียนทับเครื่องนี้ 100%
  Future<bool> pullMasterSnapshotFromCloud({bool isThai = true}) async {
    if (!_auth.isLoggedIn) return false;
    if (state.status == SyncStatus.syncing || _isPerformingSync) return false;

    final userId = _auth.currentUser!.id;
    _beginSyncLock();
    _isWritingFromSync = true;
    _setState(state.copyWith(status: SyncStatus.syncing, clearError: true));

    try {
      final base64Payload = await _fetchMasterSnapshotBase64(userId);

      if (base64Payload != null && base64Payload.isNotEmpty) {
        // 3. ปลดล็อกและเขียนทับฐานข้อมูลในเครื่องด้วย snapshot 100%
        final ok = await CloudVaultSnapshotHelper.unpackCompressedBase64ToDatabase(base64Payload, _db);
        if (!ok) {
          debugPrint('[Sync] Snapshot restore failed, falling back to full relational sync...');
          await _executeFullSync(userId, forceFullSync: true, pullOnly: true);
        } else {
          // ดึง delta เพิ่มเติมหากมีรายการใหม่กว่า snapshot (แบบ Pull-Only ไม่ส่งข้อมูลเครื่องขึ้นทับคลาวด์)
          try {
            await _executeFullSync(userId, forceFullSync: false, pullOnly: true);
          } catch (_) {}
        }
      } else {
        // Dual-Engine Fallback: หากไม่มี Snapshot blob ให้ดึงจากตารางจริงทั้งหมดบนคลาวด์ (แบบ Pull-Only)
        debugPrint('[Sync] Master snapshot blob not found, executing full relational sync...');
        await _executeFullSync(userId, forceFullSync: true, pullOnly: true);
      }

      // Ensure local recurring auto-duplicates are cleaned after pull
      try {
        await _db.transactionsDao.deduplicateTransactions();
      } catch (_) {}

      // Record automatic Time Machine checkpoint in the background (>= 6h / cross-day)
      unawaited(TimeMachineService.maybeAutoCheckpoint(
        db: _db,
        supabase: _auth.isLoggedIn ? _supabase : null,
        userId: _auth.currentUser?.id,
        deviceName: _getDeviceDisplayName(),
      ));

      final now = DateTime.now();
      _lastPushAt = now;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefLastSync, now.toIso8601String());

      final txCount = await (_db.selectOnly(_db.transactions)..addColumns([_db.transactions.id.count()]))
          .map((row) => row.read(_db.transactions.id.count()))
          .getSingle();

      if (mounted) {
        _setState(state.copyWith(
          status: SyncStatus.idle,
          lastSyncAt: now,
          masterDeviceName: 'Cloud Master Vault',
          totalSynced: txCount ?? 0,
        ));
      }
      return true;
    } catch (e) {
      debugPrint('[Sync] Error pulling master snapshot from cloud: $e');
      if (mounted) {
        _setState(state.copyWith(status: SyncStatus.error, errorMessage: e.toString()));
      }
      return false;
    } finally {
      _isWritingFromSync = false;
      _endSyncLock();
      onSyncCompleted?.call();
    }
  }

  // ─── Time Machine (Automatic Emergency Snapshots) ──────────────────────────

  Future<List<TimeMachineCheckpoint>> listTimeMachineCheckpoints() {
    return TimeMachineService.listCheckpoints(
      supabase: _auth.isLoggedIn ? _supabase : null,
      userId: _auth.currentUser?.id,
    );
  }

  Future<TimeMachineDiffReport> inspectTimeMachineDiff(TimeMachineCheckpoint checkpoint) {
    return TimeMachineService.inspectDiff(
      db: _db,
      checkpoint: checkpoint,
      supabase: _auth.isLoggedIn ? _supabase : null,
      userId: _auth.currentUser?.id,
    );
  }

  Future<bool> restoreTimeMachineCheckpoint(TimeMachineCheckpoint checkpoint) async {
    final ready = await _waitForActiveSyncIfNeeded();
    if (!ready) return false;

    final isLoggedIn = _auth.isLoggedIn;
    _beginSyncLock();
    _isWritingFromSync = true;
    bool ok = false;
    try {
      ok = await TimeMachineService.restoreCheckpoint(
        db: _db,
        checkpoint: checkpoint,
        supabase: isLoggedIn ? _supabase : null,
        userId: _auth.currentUser?.id,
        deviceName: _getDeviceDisplayName(),
        pushRestoredToCloud: null,
      );
    } finally {
      _isWritingFromSync = false;
      _endSyncLock();
    }

    if (ok) {
      if (isLoggedIn) {
        await forcePushLocalToCloud();
      }
      onSyncCompleted?.call();
    }
    return ok;
  }

  /// ดึงข้อมูลสรุปของ Master Snapshot บนคลาวด์
  Future<Map<String, dynamic>?> getMasterSnapshotInfo() async {
    if (!_auth.isLoggedIn) return null;
    final userId = _auth.currentUser!.id;

    try {
      final res = await _supabase
          .from('cloud_vault_backup')
          .select('device_name, updated_at, size_bytes, total_transactions')
          .eq('user_id', userId)
          .maybeSingle();
      if (res != null) {
        return {
          'device_name': res['device_name'] as String? ?? 'Cloud Vault',
          'updated_at': res['updated_at'] != null ? DateTime.tryParse(res['updated_at'] as String) : null,
          'size_bytes': (res['size_bytes'] as num?)?.toInt() ?? 0,
          'total_transactions': (res['total_transactions'] as num?)?.toInt() ?? 0,
        };
      }
    } catch (_) {}

    try {
      final res = await _supabase
          .from('projects')
          .select('name, updated_at, description')
          .eq('user_id', userId)
          .eq('id', '__cloud_vault_master_backup__')
          .maybeSingle();
      if (res != null) {
        final name = res['name'] as String? ?? '';
        final parts = name.split('|');
        final devName = parts.length > 1 ? parts[1].trim() : 'Cloud Vault Master Backup';
        int txCount = 0;
        if (parts.length > 2) {
          final txPart = parts[2].replaceAll(RegExp(r'[^0-9]'), '');
          txCount = int.tryParse(txPart) ?? 0;
        }
        final desc = res['description'] as String? ?? '';
        return {
          'device_name': devName,
          'updated_at': res['updated_at'] != null ? DateTime.tryParse(res['updated_at'] as String) : null,
          'size_bytes': desc.length,
          'total_transactions': txCount,
        };
      }
    } catch (_) {}

    try {
      final devState = await _supabase
          .from('sync_device_state')
          .select('active_device_name, updated_at, total_transactions')
          .eq('user_id', userId)
          .maybeSingle();
      if (devState != null) {
        return {
          'device_name': devState['active_device_name'] as String? ?? 'Cloud Synced Database',
          'updated_at': devState['updated_at'] != null ? DateTime.tryParse(devState['updated_at'] as String) : null,
          'size_bytes': 0,
          'total_transactions': (devState['total_transactions'] as num?)?.toInt() ?? 0,
        };
      }
    } catch (_) {}

    return null;
  }

  // ─── Full Sync Across All Modules ──────────────────────────────────────────

  Future<void> syncAll({bool forceFullSync = false}) async {
    if (!_auth.isLoggedIn) return;
    if (state.status == SyncStatus.syncing || _isPerformingSync) return;

    final userId = _auth.currentUser!.id;
    _beginSyncLock();
    _setState(state.copyWith(status: SyncStatus.syncing, clearError: true));

    try {
      // Fresh-device safety guard: on first login when local DB only has untouched seed data,
      // if cloud already has user data, pull-only so seed defaults never overwrite cloud Fix Cost
      // categories, accounts, or health settings.
      if (state.lastSyncAt == null && await isDatabaseVirginSeedOnly(_db)) {
        bool cloudHasData = false;
        try {
          final accSample = await _supabase
              .from('accounts')
              .select('id')
              .eq('user_id', userId)
              .limit(1) as List<dynamic>;
          final txSample = await _supabase
              .from('transactions')
              .select('id')
              .eq('user_id', userId)
              .limit(1) as List<dynamic>;
          final catSample = await _supabase
              .from('categories')
              .select('id')
              .eq('user_id', userId)
              .limit(1) as List<dynamic>;
          cloudHasData = accSample.isNotEmpty || txSample.isNotEmpty || catSample.isNotEmpty;
        } catch (e) {
          debugPrint('[Sync] Fresh-device cloud check note: $e');
        }
        if (cloudHasData) {
          debugPrint('[Sync] Fresh virgin device detected with existing cloud data -> running safe Force Pull');
          final ok = await _performForcePullCloudToLocal(userId, createSafetyBackup: false);
          if (ok) return;
        }
      }

      await _executeFullSync(userId, forceFullSync: forceFullSync);

      final devName = _getDeviceDisplayName();
      final txCount = await (_db.selectOnly(_db.transactions)..addColumns([_db.transactions.id.count()]))
          .map((row) => row.read(_db.transactions.id.count()))
          .getSingle();

      final now = DateTime.now();
      _lastPushAt = now;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefLastSync, now.toIso8601String());
      _setState(state.copyWith(
        status: SyncStatus.idle,
        lastSyncAt: now,
        masterDeviceName: devName,
        totalSynced: txCount ?? 0,
      ));
      debugPrint('[Sync] Full cross-module sync completed successfully at $now.');
    } catch (e, stack) {
      debugPrint('[Sync] Error during syncAll: $e\n$stack');
      _setState(state.copyWith(
        status: SyncStatus.error,
        errorMessage: e.toString(),
      ));
    } finally {
      _endSyncLock();
      onSyncCompleted?.call();
    }
  }

  Future<void> _executeFullSync(String userId, {bool forceFullSync = false, bool pullOnly = false}) async {
    // Purge any legacy historical settle transactions before sync
    await _db.creditCardDao.purgeHistoricalSettlements();
    if (!pullOnly) {
      try {
        await _supabase.from('transactions').delete().eq('user_id', userId).eq('tag', 'historical_settle');
      } catch (_) {}

      // 0. Auto-clean duplicates before sync to ensure local is pristine
      final preDups = await _db.transactionsDao.deduplicateTransactions();
      if (preDups.isNotEmpty && _auth.isLoggedIn) {
        const chunkSize = 150;
        for (var i = 0; i < preDups.length; i += chunkSize) {
          final chunk = preDups.sublist(i, math.min(i + chunkSize, preDups.length));
          await _supabase.from('transactions').delete().eq('user_id', userId).inFilter('id', chunk);
        }
      }
    }

    final lastSync = forceFullSync ? null : state.lastSyncAt;

    // Sync all 21 data sources across 5 dependency-ordered parallel tiers
    _isWritingFromSync = true;
    try {
      await _runTieredSync(userId, lastSync, pullOnly: pullOnly);
    } finally {
      _isWritingFromSync = false;
    }

    // 11. Repair erroneous recurring auto-posts and push soft-deletes to Supabase
    final repairedTxIds = await _db.recurringTransactionsDao.repairErroneousAutoPostsAndAlignDates();
    if (_auth.isLoggedIn) {
      if (repairedTxIds.isNotEmpty) {
        const chunkSize = 150;
        for (var i = 0; i < repairedTxIds.length; i += chunkSize) {
          final chunk = repairedTxIds.sublist(i, math.min(i + chunkSize, repairedTxIds.length));
          try {
            await _supabase
                .from('transactions')
                .update({
                  'deleted_at': DateTime.now().toUtc().toIso8601String(),
                  'updated_at': DateTime.now().toUtc().toIso8601String(),
                })
                .eq('user_id', userId)
                .inFilter('id', chunk);
          } catch (e) {
            debugPrint('[Sync] Error pushing soft-deletes for repaired transactions: $e');
          }
        }
      }
      try {
        // If any legitimate recurring transactions were restored, push their un-deleted state to Supabase
        final restoredTxs = await (_db.select(_db.transactions)
              ..where((t) =>
                  t.deletedAt.isNull() &
                  t.updatedAt.isBiggerThanValue(DateTime.now().subtract(const Duration(minutes: 5))) &
                  (t.tag.contains('recurring_auto') |
                   t.tag.contains('recurring_manual_confirmed'))))
            .get();
        if (restoredTxs.isNotEmpty) {
          final payload = restoredTxs.map((tx) => _txToJson(tx, userId)).toList();
          await _upsertTransactionsPayload(payload);
        }
        await _syncRecurring(userId, null, pushOnly: true);
      } catch (_) {}
    }

    // 12. Auto-clean duplicates after pull to guarantee zero duplicate rows locally and on cloud
    final dupTxIds = await _db.transactionsDao.deduplicateTransactions();
    if (dupTxIds.isNotEmpty && _auth.isLoggedIn) {
      const chunkSize = 150;
      for (var i = 0; i < dupTxIds.length; i += chunkSize) {
        final chunk = dupTxIds.sublist(i, math.min(i + chunkSize, dupTxIds.length));
        try {
          await _supabase.from('transactions').delete().eq('user_id', userId).inFilter('id', chunk);
        } catch (e) {
          debugPrint('[Sync] Error deleting duplicates from Supabase: $e');
        }
      }
    }

    // 13. Self-heal any orphaned buy lots / sell sales, deduplicate, and reconcile lot states
    await _healAndReconcileInvestmentsAfterSync(
      userId,
      pushFixesToCloud: !pullOnly,
    );

    // 14. Auto Time Machine checkpoint in background
    unawaited(TimeMachineService.maybeAutoCheckpoint(
      db: _db,
      supabase: _supabase,
      userId: userId,
      deviceName: _getDeviceDisplayName(),
    ));

    // Update Device State on Supabase (Active Device Wins)
    if (!pullOnly) {
      try {
        final deviceId = await _getOrCreateDeviceId();
        final devName = _getDeviceDisplayName();
        final txCount = await (_db.selectOnly(_db.transactions)..addColumns([_db.transactions.id.count()]))
            .map((row) => row.read(_db.transactions.id.count()))
            .getSingle();
        await _supabase.from('sync_device_state').upsert({
          'user_id': userId,
          'active_device_id': deviceId,
          'active_device_name': devName,
          'total_transactions': txCount ?? 0,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        });
      } catch (_) {}
    }
  }

  /// ซิงค์ข้อมูลทั้ง 22 แหล่งแบบคู่ขนานตามลำดับความสัมพันธ์ (Dependency-Ordered 5 Parallel Tiers)
  Future<int> _runTieredSync(
    String userId,
    DateTime? lastSync, {
    bool pushOnly = false,
    bool pullOnly = false,
    bool fullSafePull = false,
    bool reconcileTransactions = false,
    Set<String>? missingCloudTables,
    Set<String>? missingCloudColumns,
  }) async {
    final res = await _runTieredSyncWithStats(
      userId,
      lastSync,
      pushOnly: pushOnly,
      pullOnly: pullOnly,
      fullSafePull: fullSafePull,
      reconcileTransactions: reconcileTransactions,
      missingCloudTables: missingCloudTables,
      missingCloudColumns: missingCloudColumns,
    );
    return res.pulled;
  }

  Future<({int pulled, int txPushed, int txPulled})> _runTieredSyncWithStats(
    String userId,
    DateTime? lastSync, {
    bool pushOnly = false,
    bool pullOnly = false,
    bool fullSafePull = false,
    bool reconcileTransactions = false,
    Set<String>? missingCloudTables,
    Set<String>? missingCloudColumns,
  }) async {
    int totalPulled = 0;
    int txPushed = 0;
    int txPulled = 0;

    // Tier 1: Independent root tables + custom user preferences
    final tier1Counts = await Future.wait([
      _syncAccounts(
        userId,
        lastSync,
        pushOnly: pushOnly,
        pullOnly: pullOnly,
        fullSafePull: fullSafePull,
        missingCloudColumns: missingCloudColumns,
      ),
      _syncCategories(
        userId,
        lastSync,
        pushOnly: pushOnly,
        pullOnly: pullOnly,
        fullSafePull: fullSafePull,
        missingCloudColumns: missingCloudColumns,
      ),
      _syncInvestmentPortfolios(
        userId,
        lastSync,
        pushOnly: pushOnly,
        pullOnly: pullOnly,
        fullSafePull: fullSafePull,
        missingCloudTables: missingCloudTables,
      ),
      _syncFxRates(
        userId,
        lastSync,
        pushOnly: pushOnly,
        pullOnly: pullOnly,
        fullSafePull: fullSafePull,
        missingCloudTables: missingCloudTables,
      ),
      _syncInsurance(
        userId,
        lastSync,
        pushOnly: pushOnly,
        pullOnly: pullOnly,
        fullSafePull: fullSafePull,
      ),
      _syncProjects(
        userId,
        lastSync,
        pushOnly: pushOnly,
        pullOnly: pullOnly,
        fullSafePull: fullSafePull,
      ),
      _syncTaxResidencyRecords(
        userId,
        lastSync,
        pushOnly: pushOnly,
        pullOnly: pullOnly,
        fullSafePull: fullSafePull,
        missingCloudTables: missingCloudTables,
      ),
      _syncFinancialHealthSettings(
        userId,
        lastSync,
        pushOnly: pushOnly,
        pullOnly: pullOnly,
        fullSafePull: fullSafePull,
        missingCloudTables: missingCloudTables,
      ),
    ]);
    for (final c in tier1Counts) {
      totalPulled += c;
    }

    // Tier 2: Tables depending on accounts / categories / portfolios
    final tier2Counts = await Future.wait([
      _syncLiabilities(
        userId,
        lastSync,
        pushOnly: pushOnly,
        pullOnly: pullOnly,
        fullSafePull: fullSafePull,
      ),
      _syncAssets(
        userId,
        lastSync,
        pushOnly: pushOnly,
        pullOnly: pullOnly,
        fullSafePull: fullSafePull,
        missingCloudColumns: missingCloudColumns,
      ),
      _syncBudgets(
        userId,
        lastSync,
        pushOnly: pushOnly,
        pullOnly: pullOnly,
        fullSafePull: fullSafePull,
      ),
      _syncRecurring(
        userId,
        lastSync,
        pushOnly: pushOnly,
        pullOnly: pullOnly,
        fullSafePull: fullSafePull,
      ),
      _syncBalanceSnapshots(
        userId,
        lastSync,
        pushOnly: pushOnly,
        pullOnly: pullOnly,
        fullSafePull: fullSafePull,
        missingCloudTables: missingCloudTables,
      ),
    ]);
    for (final c in tier2Counts) {
      totalPulled += c;
    }

    // Tier 3: Transactions and market asset prices
    if (reconcileTransactions && !pushOnly && !pullOnly) {
      final results = await Future.wait([
        _reconcileTransactionsWithCloud(userId),
        _syncAssetPrices(
          userId,
          lastSync,
          pushOnly: pushOnly,
          pullOnly: pullOnly,
          fullSafePull: fullSafePull,
          missingCloudTables: missingCloudTables,
        ),
      ]);
      final txRes = results[0] as ({int pushed, int pulled});
      final pricePulled = results[1] as int;
      txPushed = txRes.pushed;
      txPulled = txRes.pulled;
      totalPulled += txPulled + pricePulled;
    } else {
      final tier3Counts = await Future.wait([
        _syncTransactions(userId, lastSync, pushOnly: pushOnly, pullOnly: pullOnly),
        _syncAssetPrices(
          userId,
          lastSync,
          pushOnly: pushOnly,
          pullOnly: pullOnly,
          fullSafePull: fullSafePull,
          missingCloudTables: missingCloudTables,
        ),
      ]);
      txPulled = tier3Counts[0];
      totalPulled += tier3Counts[0] + tier3Counts[1];
    }

    // Tier 4: Records referencing transactions / assets / accounts
    final tier4Counts = await Future.wait([
      _syncCreditCardInstallments(
        userId,
        lastSync,
        pushOnly: pushOnly,
        pullOnly: pullOnly,
        fullSafePull: fullSafePull,
        missingCloudTables: missingCloudTables,
      ),
      _syncInvestmentLots(
        userId,
        lastSync,
        pushOnly: pushOnly,
        pullOnly: pullOnly,
        fullSafePull: fullSafePull,
        missingCloudTables: missingCloudTables,
      ),
      _syncInvestmentIncomes(
        userId,
        lastSync,
        pushOnly: pushOnly,
        pullOnly: pullOnly,
        fullSafePull: fullSafePull,
        missingCloudTables: missingCloudTables,
      ),
      _syncTaxDeductions(
        userId,
        lastSync,
        pushOnly: pushOnly,
        pullOnly: pullOnly,
        fullSafePull: fullSafePull,
        missingCloudTables: missingCloudTables,
      ),
      _syncForeignRemittances(
        userId,
        lastSync,
        pushOnly: pushOnly,
        pullOnly: pullOnly,
        fullSafePull: fullSafePull,
        missingCloudTables: missingCloudTables,
      ),
    ]);
    for (final c in tier4Counts) {
      totalPulled += c;
    }

    // Tier 5: Investment sales (references both investment_lots and transactions)
    totalPulled += await _syncInvestmentSales(
      userId,
      lastSync,
      pushOnly: pushOnly,
      pullOnly: pullOnly,
      fullSafePull: fullSafePull,
      missingCloudTables: missingCloudTables,
    );

    return (pulled: totalPulled, txPushed: txPushed, txPulled: txPulled);
  }

  // ─── 1. Accounts ────────────────────────────────────────────────────────────

  Future<void> _upsertWithOptionalColumnFallback({
    required String tableName,
    required List<Map<String, dynamic>> payload,
    required List<String> optionalColumns,
    int chunkSize = 15,
    Set<String>? missingCloudColumns,
  }) async {
    final strippedColumns = <String>{};
    for (var i = 0; i < payload.length; i += chunkSize) {
      final rawChunk = payload.sublist(i, math.min(i + chunkSize, payload.length));
      var currentChunk = rawChunk.map((row) {
        final copy = Map<String, dynamic>.from(row);
        for (final col in strippedColumns) {
          copy.remove(col);
        }
        return copy;
      }).toList();

      while (true) {
        try {
          await _upsertUserScopedRows(tableName, currentChunk);
          break;
        } catch (e) {
          final errStr = e.toString();
          String? culprit;
          for (final col in optionalColumns) {
            if (!strippedColumns.contains(col) && errStr.contains("'$col'")) {
              culprit = col;
              break;
            }
          }
          if (culprit == null && errStr.contains('PGRST204')) {
            for (final col in optionalColumns) {
              if (!strippedColumns.contains(col)) {
                culprit = col;
                break;
              }
            }
          }
          if (culprit != null) {
            strippedColumns.add(culprit);
            missingCloudColumns?.add('$tableName.$culprit');
            currentChunk = currentChunk.map((row) {
              final copy = Map<String, dynamic>.from(row);
              copy.remove(culprit);
              return copy;
            }).toList();
            continue;
          }
          rethrow;
        }
      }
    }
  }

  Future<int> _syncAccounts(
    String userId,
    DateTime? lastSync, {
    bool pushOnly = false,
    bool pullOnly = false,
    bool fullSafePull = false,
    Set<String>? missingCloudColumns,
  }) async {
    List<dynamic> cloudRows = const [];
    Map<String, DateTime> cloudUpdatedMap = {};
    final shouldPullBeforePush = !pushOnly && !pullOnly;

    if (!pushOnly) {
      final pullLastSync = (fullSafePull || shouldPullBeforePush) ? null : lastSync;
      cloudRows = await _fetchAllCloudRows('accounts', userId, updatedAfter: pullLastSync);
      cloudUpdatedMap = {
        for (final r in cloudRows)
          if ((r as Map<String, dynamic>)['id'] is String && r['updated_at'] is String)
            r['id'] as String: DateTime.parse(r['updated_at'] as String).toUtc(),
      };
    }

    if (!pullOnly) {
      final q = _db.select(_db.accounts);
      if (lastSync != null) q.where((t) => t.updatedAt.isBiggerThanValue(lastSync));
      final candidateRows = await q.get();
      final localRows = shouldPullBeforePush
          ? candidateRows
              .where((a) => shouldPushRowOverCloud(
                    localUpdatedAt: a.updatedAt,
                    cloudUpdatedAt: cloudUpdatedMap[a.id],
                    seedEpoch: SeedData.seedEpoch,
                  ))
              .toList()
          : candidateRows;

      if (localRows.isNotEmpty) {
        final payload = localRows.map((a) => {
          'id': a.id,
          'user_id': userId,
          'name': a.name,
          'account_type': a.accountType,
          'currency_code': a.currencyCode,
          'is_domestic': a.isDomestic,
          'closing_day': a.closingDay,
          'due_day': a.dueDay,
          'credit_limit_satang': a.creditLimitSatang,
          'icon': a.icon,
          'is_default': a.isDefault,
          'is_active': a.isActive,
          'sync_version': a.syncVersion,
          'created_at': a.createdAt.toUtc().toIso8601String(),
          'updated_at': a.updatedAt.toUtc().toIso8601String(),
          'deleted_at': a.deletedAt?.toUtc().toIso8601String(),
        }).toList();

        await _upsertWithOptionalColumnFallback(
          tableName: 'accounts',
          payload: payload,
          optionalColumns: const ['is_default', 'icon'],
          chunkSize: 10,
          missingCloudColumns: missingCloudColumns,
        );
      }
    }

    if (pushOnly) return 0;

    int pulled = 0;
    if (cloudRows.isNotEmpty) {
      final localAccounts = await _db.select(_db.accounts).get();
      final localIconMap = {for (final a in localAccounts) a.id: a.icon};
      final localDefaultMap = {for (final a in localAccounts) a.id: a.isDefault};
      final localUpdatedMap = {for (final a in localAccounts) a.id: a.updatedAt};
      final seedCutoffUtc = SeedData.seedEpoch.toUtc().add(const Duration(seconds: 5));

      await _db.batch((batch) {
        for (final r in cloudRows) {
          final row = r as Map<String, dynamic>;
          final accountId = row['id'] as String;
          final cloudUpdated = DateTime.parse(row['updated_at'] as String).toLocal();
          final localUpdated = localUpdatedMap[accountId];
          final localIsSeed = localUpdated != null && !localUpdated.toUtc().isAfter(seedCutoffUtc);
          if (localUpdated != null && !localIsSeed && !cloudUpdated.isAfter(localUpdated)) continue;

          if (!row.containsKey('icon')) {
            missingCloudColumns?.add('accounts.icon');
          }
          final cloudIcon = row['icon'] as String?;
          final iconToSave =
              (cloudIcon != null && cloudIcon.isNotEmpty) ? cloudIcon : localIconMap[accountId];
          final defaultToSave = row.containsKey('is_default')
              ? (row['is_default'] as bool? ?? false)
              : (localDefaultMap[accountId] ?? false);

          pulled++;
          batch.insert(
            _db.accounts,
            AccountsCompanion(
              id: Value(accountId),
              name: Value(row['name'] as String),
              accountType: Value(row['account_type'] as String),
              currencyCode: Value(row['currency_code'] as String? ?? 'THB'),
              isDomestic: Value(row['is_domestic'] as bool? ?? true),
              closingDay: Value(row['closing_day'] as int?),
              dueDay: Value(row['due_day'] as int?),
              creditLimitSatang: Value(row['credit_limit_satang'] as int?),
              icon: Value(iconToSave),
              isDefault: Value(defaultToSave),
              isActive: Value(row['is_active'] as bool? ?? true),
              syncVersion: Value((row['sync_version'] as num?)?.toInt() ?? 1),
              createdAt: Value(DateTime.parse(row['created_at'] as String).toLocal()),
              updatedAt: Value(cloudUpdated),
              deletedAt: Value(row['deleted_at'] != null ? DateTime.parse(row['deleted_at'] as String).toLocal() : null),
            ),
            mode: InsertMode.insertOrReplace,
          );
        }
      });
    }
    return pulled;
  }

  // ─── 2. Categories ──────────────────────────────────────────────────────────

  Future<int> _syncCategories(
    String userId,
    DateTime? lastSync, {
    bool pushOnly = false,
    bool pullOnly = false,
    bool fullSafePull = false,
    Set<String>? missingCloudColumns,
  }) async {
    List<dynamic> cloudRows = const [];
    Map<String, DateTime> cloudUpdatedMap = {};
    final shouldPullBeforePush = !pushOnly && !pullOnly;

    if (!pushOnly) {
      final pullLastSync = (fullSafePull || shouldPullBeforePush) ? null : lastSync;
      cloudRows = await _fetchAllCloudRows('categories', userId, updatedAfter: pullLastSync);
      cloudUpdatedMap = {
        for (final r in cloudRows)
          if ((r as Map<String, dynamic>)['id'] is String && r['updated_at'] is String)
            r['id'] as String: DateTime.parse(r['updated_at'] as String).toUtc(),
      };
    }

    if (!pullOnly) {
      final q = _db.select(_db.categories);
      if (lastSync != null) q.where((c) => c.updatedAt.isBiggerThanValue(lastSync));
      final candidateRows = await q.get();
      final localRows = shouldPullBeforePush
          ? candidateRows
              .where((c) => shouldPushRowOverCloud(
                    localUpdatedAt: c.updatedAt,
                    cloudUpdatedAt: cloudUpdatedMap[c.id],
                    seedEpoch: SeedData.seedEpoch,
                  ))
              .toList()
          : candidateRows;

      if (localRows.isNotEmpty) {
        final payload = localRows.map((c) => {
          'id': c.id,
          'user_id': userId,
          'name_th': c.nameTh,
          'name_en': c.nameEn,
          'category_type': c.categoryType,
          'parent_id': c.parentId,
          'tax_income_type': c.taxIncomeType,
          'icon': c.icon,
          'color': c.color,
          'is_system': c.isSystem,
          'is_active': c.isActive,
          'exclude_from_budget': c.excludeFromBudget,
          'sort_order': c.sortOrder,
          'sync_version': c.syncVersion,
          'created_at': c.createdAt.toUtc().toIso8601String(),
          'updated_at': c.updatedAt.toUtc().toIso8601String(),
          'deleted_at': c.deletedAt?.toUtc().toIso8601String(),
        }).toList();
        await _upsertWithOptionalColumnFallback(
          tableName: 'categories',
          payload: payload,
          optionalColumns: const ['exclude_from_budget', 'sort_order', 'color', 'icon'],
          chunkSize: 15,
          missingCloudColumns: missingCloudColumns,
        );
      }
    }

    if (pushOnly) return 0;

    int pulled = 0;
    if (cloudRows.isNotEmpty) {
      final localCategories = await _db.select(_db.categories).get();
      final localIconMap = {for (final c in localCategories) c.id: c.icon};
      final localColorMap = {for (final c in localCategories) c.id: c.color};
      final localExcludeMap = {for (final c in localCategories) c.id: c.excludeFromBudget};
      final localUpdatedMap = {for (final c in localCategories) c.id: c.updatedAt};
      final seedCutoffUtc = SeedData.seedEpoch.toUtc().add(const Duration(seconds: 5));

      await _db.batch((batch) {
        for (final r in cloudRows) {
          final row = r as Map<String, dynamic>;
          final categoryId = row['id'] as String;
          final cloudUpdated = DateTime.parse(row['updated_at'] as String).toLocal();
          final localUpdated = localUpdatedMap[categoryId];
          final localIsSeed = localUpdated != null && !localUpdated.toUtc().isAfter(seedCutoffUtc);
          if (localUpdated != null && !localIsSeed && !cloudUpdated.isAfter(localUpdated)) continue;

          if (!row.containsKey('icon')) {
            missingCloudColumns?.add('categories.icon');
          }
          if (!row.containsKey('color')) {
            missingCloudColumns?.add('categories.color');
          }
          if (!row.containsKey('exclude_from_budget')) {
            missingCloudColumns?.add('categories.exclude_from_budget');
          }
          final cloudIcon = row['icon'] as String?;
          final iconToSave =
              (cloudIcon != null && cloudIcon.isNotEmpty) ? cloudIcon : localIconMap[categoryId];
          final cloudColor = row['color'] as String?;
          final colorToSave =
              (cloudColor != null && cloudColor.isNotEmpty) ? cloudColor : localColorMap[categoryId];
          final excludeToSave = row.containsKey('exclude_from_budget')
              ? (row['exclude_from_budget'] as bool? ?? false)
              : (localExcludeMap[categoryId] ?? false);

          pulled++;
          batch.insert(
            _db.categories,
            CategoriesCompanion(
              id: Value(categoryId),
              nameTh: Value(row['name_th'] as String? ?? ''),
              nameEn: Value(row['name_en'] as String? ?? ''),
              categoryType: Value(row['category_type'] as String),
              parentId: Value(row['parent_id'] as String?),
              taxIncomeType: Value(row['tax_income_type'] as String?),
              icon: Value(iconToSave),
              color: Value(colorToSave),
              isSystem: Value(row['is_system'] as bool? ?? false),
              isActive: Value(row['is_active'] as bool? ?? true),
              excludeFromBudget: Value(excludeToSave),
              sortOrder: Value(row['sort_order'] as int? ?? 0),
              syncVersion: Value((row['sync_version'] as num?)?.toInt() ?? 1),
              createdAt: Value(DateTime.parse(row['created_at'] as String).toLocal()),
              updatedAt: Value(cloudUpdated),
              deletedAt: Value(row['deleted_at'] != null ? DateTime.parse(row['deleted_at'] as String).toLocal() : null),
            ),
            mode: InsertMode.insertOrReplace,
          );
        }
      });
    }
    return pulled;
  }

  // ─── 2.5 Investment Portfolios ──────────────────────────────────────────────

  Future<int> _syncInvestmentPortfolios(
    String userId,
    DateTime? lastSync, {
    bool pushOnly = false,
    bool pullOnly = false,
    bool fullSafePull = false,
    Set<String>? missingCloudTables,
  }) async {
    int pulled = 0;
    try {
      if (!pullOnly) {
        final q = _db.select(_db.investmentPortfolios);
        if (lastSync != null) q.where((t) => t.updatedAt.isBiggerThanValue(lastSync));
        final localRows = await q.get();

        if (localRows.isNotEmpty) {
          final payload = localRows.map((p) => {
            'id': p.id,
            'user_id': userId,
            'name': p.name,
            'description': p.description,
            'color': p.color,
            'is_default': p.isDefault,
            'sync_version': p.syncVersion,
            'created_at': p.createdAt.toUtc().toIso8601String(),
            'updated_at': p.updatedAt.toUtc().toIso8601String(),
            'deleted_at': p.deletedAt?.toUtc().toIso8601String(),
          }).toList();

          try {
            await _upsertUserScopedRows('investment_portfolios', payload);
          } catch (e) {
            _recordIfMissingTable(e, 'investment_portfolios', missingCloudTables);
            debugPrint('[Sync] investment_portfolios push note: $e');
            if (pushOnly && !isMissingCloudTableError(e)) rethrow;
          }
        }
      }

      if (pushOnly) return 0;

      try {
        final pullLastSync = fullSafePull ? null : lastSync;
        final cloudRows =
            await _fetchAllCloudRows('investment_portfolios', userId, updatedAfter: pullLastSync);

        if (cloudRows.isNotEmpty) {
          final existingRows = await _db.select(_db.investmentPortfolios).get();
          final existingUpdated = {for (final r in existingRows) r.id: r.updatedAt};

          await _db.batch((batch) {
            for (final r in cloudRows) {
              final row = r as Map<String, dynamic>;
              final id = row['id'] as String;
              final cloudUpdated = DateTime.parse(row['updated_at'] as String).toLocal();
              final localUpdated = existingUpdated[id];
              if (localUpdated != null && !cloudUpdated.isAfter(localUpdated)) continue;

              pulled++;
              batch.insert(
                _db.investmentPortfolios,
                InvestmentPortfoliosCompanion(
                  id: Value(id),
                  name: Value(row['name'] as String),
                  description: Value(row['description'] as String?),
                  color: Value(row['color'] as String?),
                  isDefault: Value(row['is_default'] as bool? ?? false),
                  syncVersion: Value((row['sync_version'] as num?)?.toInt() ?? 1),
                  createdAt: Value(DateTime.parse(row['created_at'] as String).toLocal()),
                  updatedAt: Value(cloudUpdated),
                  deletedAt: Value(row['deleted_at'] != null ? DateTime.parse(row['deleted_at'] as String).toLocal() : null),
                ),
                mode: InsertMode.insertOrReplace,
              );
            }
          });
        }
      } catch (e) {
        _recordIfMissingTable(e, 'investment_portfolios', missingCloudTables);
        debugPrint('[Sync] investment_portfolios pull note: $e');
      }
    } catch (e) {
      _recordIfMissingTable(e, 'investment_portfolios', missingCloudTables);
      debugPrint('[Sync] _syncInvestmentPortfolios error: $e');
      if (pushOnly && !isMissingCloudTableError(e)) rethrow;
    }
    return pulled;
  }

  // ─── 3. Assets (Investments) ────────────────────────────────────────────────

  Future<int> _syncAssets(
    String userId,
    DateTime? lastSync, {
    bool pushOnly = false,
    bool pullOnly = false,
    bool fullSafePull = false,
    Set<String>? missingCloudColumns,
  }) async {
    int pulled = 0;
    try {
      if (!pullOnly) {
        final q = _db.select(_db.assets);
        if (lastSync != null) q.where((t) => t.updatedAt.isBiggerThanValue(lastSync));
        final localRows = (await q.get()).toList();

        // During delta sync, also upload any active local assets missing on Supabase
        if (lastSync != null) {
          try {
            final cloudAssetIdRows =
                await _fetchAllCloudRows('assets', userId, columns: 'id');
            final cloudIds = {
              for (final r in cloudAssetIdRows) (r as Map<String, dynamic>)['id'] as String,
            };
            final queuedIds = {for (final a in localRows) a.id};
            final activeLocalAssets =
                await (_db.select(_db.assets)..where((a) => a.deletedAt.isNull())).get();
            for (final asset in activeLocalAssets) {
              if (!queuedIds.contains(asset.id) && !cloudIds.contains(asset.id)) {
                localRows.add(asset);
              }
            }
          } catch (_) {}
        }

        if (localRows.isNotEmpty) {
          final payload = localRows.map((a) => {
            'id': a.id,
            'user_id': userId,
            'symbol': a.symbol,
            'name': a.name,
            'asset_type': a.assetType,
            'currency_code': a.currencyCode,
            'default_account_id': a.defaultAccountId,
            'icon': a.icon,
            'portfolio_id': a.portfolioId,
            'market': a.market,
            'note': a.note,
            'extra_details_json': a.extraDetailsJson,
            'created_at': a.createdAt.toUtc().toIso8601String(),
            'updated_at': a.updatedAt.toUtc().toIso8601String(),
            'deleted_at': a.deletedAt?.toUtc().toIso8601String(),
          }).toList();

          await _upsertWithOptionalColumnFallback(
            tableName: 'assets',
            payload: payload,
            optionalColumns: const ['portfolio_id', 'icon', 'market', 'extra_details_json'],
            chunkSize: 15,
            missingCloudColumns: missingCloudColumns,
          );
        }
      }

      if (pushOnly) return 0;

      DateTime? pullLastSync = fullSafePull ? null : lastSync;
      final referencedActiveAssetIds = await _getAssetIdsReferencedByActiveTransactions();
      if (pullLastSync != null) {
        final activeLocalAssetIds = (await (_db.select(_db.assets)..where((a) => a.deletedAt.isNull())).get())
            .map((a) => a.id)
            .toSet();
        if (referencedActiveAssetIds.any((id) => !activeLocalAssetIds.contains(id))) {
          pullLastSync = null;
        }
      }
      final cloudRows = await _fetchAllCloudRows('assets', userId, updatedAfter: pullLastSync);

      if (cloudRows.isNotEmpty) {
        final localAssets = await _db.select(_db.assets).get();
        final localIconMap = {for (final a in localAssets) a.id: a.icon};
        final localPortfolioMap = {for (final a in localAssets) a.id: a.portfolioId};
        final localUpdatedMap = {for (final a in localAssets) a.id: a.updatedAt};
        final localDeletedMap = {for (final a in localAssets) a.id: a.deletedAt};

        await _db.batch((batch) {
          for (final r in cloudRows) {
            final row = r as Map<String, dynamic>;
            final assetId = row['id'] as String;
            final cloudUpdated = DateTime.parse(row['updated_at'] as String).toLocal();
            final cloudDeleted = row['deleted_at'] != null ? DateTime.parse(row['deleted_at'] as String).toLocal() : null;
            final localUpdated = localUpdatedMap[assetId];
            final localDeleted = localDeletedMap[assetId];
            final shouldRestoreReferenced =
                cloudDeleted == null && localDeleted != null && referencedActiveAssetIds.contains(assetId);
            if (!shouldRestoreReferenced && localUpdated != null && !cloudUpdated.isAfter(localUpdated)) continue;

            if (!row.containsKey('portfolio_id')) {
              missingCloudColumns?.add('assets.portfolio_id');
            }
            if (!row.containsKey('icon')) {
              missingCloudColumns?.add('assets.icon');
            }
            final cloudIcon = row['icon'] as String?;
            final iconToSave =
                (cloudIcon != null && cloudIcon.isNotEmpty) ? cloudIcon : localIconMap[assetId];
            final cloudPortfolioId = row['portfolio_id'] as String?;
            // Preserve local portfolioId if cloud row omits it or returns empty/null
            final portfolioIdToSave =
                (cloudPortfolioId != null && cloudPortfolioId.isNotEmpty)
                    ? cloudPortfolioId
                    : localPortfolioMap[assetId];

            pulled++;
            batch.insert(
              _db.assets,
              AssetsCompanion(
                id: Value(assetId),
                symbol: Value(row['symbol'] as String),
                name: Value(row['name'] as String),
                assetType: Value(row['asset_type'] as String),
                currencyCode: Value(row['currency_code'] as String? ?? 'THB'),
                defaultAccountId: Value(row['default_account_id'] as String? ?? '00000000-0000-4000-8000-000000000001'),
                icon: Value(iconToSave),
                portfolioId: Value(portfolioIdToSave),
                market: Value(row['market'] as String?),
                note: Value(row['note'] as String?),
                extraDetailsJson: Value(row['extra_details_json'] as String?),
                createdAt: Value(DateTime.parse(row['created_at'] as String).toLocal()),
                updatedAt: Value(cloudUpdated),
                deletedAt: Value(row['deleted_at'] != null ? DateTime.parse(row['deleted_at'] as String).toLocal() : null),
              ),
              mode: InsertMode.insertOrReplace,
            );
          }
        });
      }
    } catch (e) {
      debugPrint('[Sync] Assets sync info: $e');
      if (pushOnly && !isMissingCloudTableError(e)) rethrow;
    }
    return pulled;
  }

  // ─── 3.5 FX Rates & Asset Prices ───────────────────────────────────────────

  Future<int> _syncFxRates(
    String userId,
    DateTime? lastSync, {
    bool pushOnly = false,
    bool pullOnly = false,
    bool fullSafePull = false,
    Set<String>? missingCloudTables,
  }) async {
    int pulled = 0;
    try {
      if (!pullOnly) {
        final q = _db.select(_db.fxRates);
        if (lastSync != null) q.where((t) => t.updatedAt.isBiggerThanValue(lastSync));
        final localRows = await q.get();

        if (localRows.isNotEmpty) {
          const chunkSize = 150;
          for (var i = 0; i < localRows.length; i += chunkSize) {
            final chunk = localRows.sublist(i, math.min(i + chunkSize, localRows.length));
            final payload = chunk
                .map((f) => {
                      'id': f.id,
                      'user_id': userId,
                      'base_currency': f.baseCurrency,
                      'target_currency': f.targetCurrency,
                      'rate': f.rate,
                      'effective_date': f.effectiveDate.toUtc().toIso8601String(),
                      'note': f.note,
                      'created_at': f.createdAt.toUtc().toIso8601String(),
                      'updated_at': f.updatedAt.toUtc().toIso8601String(),
                      'deleted_at': f.deletedAt?.toUtc().toIso8601String(),
                    })
                .toList();
            try {
              await _upsertUserScopedRows('fx_rates', payload);
            } catch (e) {
              _recordIfMissingTable(e, 'fx_rates', missingCloudTables);
              debugPrint('[Sync] fx_rates push note: $e');
              if (pushOnly && !isMissingCloudTableError(e)) rethrow;
            }
          }
        }
      }

      if (pushOnly) return 0;

      try {
        final pullLastSync = fullSafePull ? null : lastSync;
        final cloudRows = await _fetchAllCloudRows('fx_rates', userId, updatedAfter: pullLastSync);

        if (cloudRows.isNotEmpty) {
          final localCurrencies = await _db.select(_db.currencies).get();
          final validCodes = localCurrencies.map((c) => c.code).toSet();
          final existingRows = await _db.select(_db.fxRates).get();
          final existingUpdatedMap = {for (final f in existingRows) f.id: f.updatedAt};

          await _db.batch((batch) {
            for (final r in cloudRows) {
              final row = r as Map<String, dynamic>;
              final base = row['base_currency'] as String;
              final target = row['target_currency'] as String;
              if (!validCodes.contains(base) || !validCodes.contains(target)) continue;

              final id = row['id'] as String;
              final cloudUpdated = DateTime.parse(row['updated_at'] as String).toLocal();
              final localUpdated = existingUpdatedMap[id];
              if (localUpdated != null && !cloudUpdated.isAfter(localUpdated)) continue;

              pulled++;
              batch.insert(
                _db.fxRates,
                FxRatesCompanion(
                  id: Value(id),
                  baseCurrency: Value(base),
                  targetCurrency: Value(target),
                  rate: Value(row['rate'] as String),
                  effectiveDate: Value(DateTime.parse(row['effective_date'] as String).toLocal()),
                  note: Value(row['note'] as String?),
                  createdAt: Value(DateTime.parse(row['created_at'] as String).toLocal()),
                  updatedAt: Value(cloudUpdated),
                  deletedAt: Value(
                    row['deleted_at'] != null ? DateTime.parse(row['deleted_at'] as String).toLocal() : null,
                  ),
                ),
                mode: InsertMode.insertOrReplace,
              );
            }
          });
        }
      } catch (e) {
        _recordIfMissingTable(e, 'fx_rates', missingCloudTables);
        debugPrint('[Sync] fx_rates pull note: $e');
      }
    } catch (e) {
      _recordIfMissingTable(e, 'fx_rates', missingCloudTables);
      debugPrint('[Sync] _syncFxRates error: $e');
      if (pushOnly && !isMissingCloudTableError(e)) rethrow;
    }
    return pulled;
  }

  Future<int> _syncAssetPrices(
    String userId,
    DateTime? lastSync, {
    bool pushOnly = false,
    bool pullOnly = false,
    bool fullSafePull = false,
    Set<String>? missingCloudTables,
  }) async {
    int pulled = 0;
    try {
      if (!pullOnly) {
        final q = _db.select(_db.assetPrices);
        if (lastSync != null) q.where((t) => t.updatedAt.isBiggerThanValue(lastSync));
        final localRows = await q.get();

        if (localRows.isNotEmpty) {
          const chunkSize = 150;
          for (var i = 0; i < localRows.length; i += chunkSize) {
            final chunk = localRows.sublist(i, math.min(i + chunkSize, localRows.length));
            final payload = chunk
                .map((p) => {
                      'id': p.id,
                      'user_id': userId,
                      'asset_id': p.assetId,
                      'price_date': p.priceDate.toUtc().toIso8601String(),
                      'market_price_original_satang': p.marketPriceOriginalSatang,
                      'fx_rate': p.fxRate,
                      'market_price_thb_satang': p.marketPriceThbSatang,
                      'market_price_original': p.marketPriceOriginal,
                      'market_price_thb': p.marketPriceThb,
                      'created_at': p.createdAt.toUtc().toIso8601String(),
                      'updated_at': p.updatedAt.toUtc().toIso8601String(),
                      'deleted_at': p.deletedAt?.toUtc().toIso8601String(),
                    })
                .toList();
            try {
              await _upsertUserScopedRows('asset_prices', payload);
            } catch (e) {
              _recordIfMissingTable(e, 'asset_prices', missingCloudTables);
              debugPrint('[Sync] asset_prices push note: $e');
              if (pushOnly && !isMissingCloudTableError(e)) rethrow;
            }
          }
        }
      }

      if (pushOnly) return 0;

      try {
        final pullLastSync = fullSafePull ? null : lastSync;
        final cloudRows =
            await _fetchAllCloudRows('asset_prices', userId, updatedAfter: pullLastSync);

        if (cloudRows.isNotEmpty) {
          final localAssets = await _db.select(_db.assets).get();
          final validAssetIds = localAssets.map((a) => a.id).toSet();
          final existingRows = await _db.select(_db.assetPrices).get();
          final existingUpdatedMap = {for (final p in existingRows) p.id: p.updatedAt};

          await _db.batch((batch) {
            for (final r in cloudRows) {
              final row = r as Map<String, dynamic>;
              final assetId = row['asset_id'] as String;
              if (!validAssetIds.contains(assetId)) continue;

              final id = row['id'] as String;
              final cloudUpdated = DateTime.parse(row['updated_at'] as String).toLocal();
              final localUpdated = existingUpdatedMap[id];
              if (localUpdated != null && !cloudUpdated.isAfter(localUpdated)) continue;

              pulled++;
              batch.insert(
                _db.assetPrices,
                AssetPricesCompanion(
                  id: Value(id),
                  assetId: Value(assetId),
                  priceDate: Value(DateTime.parse(row['price_date'] as String).toLocal()),
                  marketPriceOriginalSatang: Value((row['market_price_original_satang'] as num).toInt()),
                  fxRate: Value(row['fx_rate'] as String? ?? '1.000000'),
                  marketPriceThbSatang: Value((row['market_price_thb_satang'] as num).toInt()),
                  marketPriceOriginal: Value(row['market_price_original'] as String?),
                  marketPriceThb: Value(row['market_price_thb'] as String?),
                  createdAt: Value(DateTime.parse(row['created_at'] as String).toLocal()),
                  updatedAt: Value(cloudUpdated),
                  deletedAt: Value(
                    row['deleted_at'] != null ? DateTime.parse(row['deleted_at'] as String).toLocal() : null,
                  ),
                ),
                mode: InsertMode.insertOrReplace,
              );
            }
          });
          await _db.investmentsDao.deduplicateAssetPrices();
        }
      } catch (e) {
        _recordIfMissingTable(e, 'asset_prices', missingCloudTables);
        debugPrint('[Sync] asset_prices pull note: $e');
      }
    } catch (e) {
      _recordIfMissingTable(e, 'asset_prices', missingCloudTables);
      debugPrint('[Sync] _syncAssetPrices error: $e');
      if (pushOnly && !isMissingCloudTableError(e)) rethrow;
    }
    return pulled;
  }

  // ─── 4. Insurance Policies ──────────────────────────────────────────────────

  Future<int> _syncInsurance(
    String userId,
    DateTime? lastSync, {
    bool pushOnly = false,
    bool pullOnly = false,
    bool fullSafePull = false,
  }) async {
    int pulled = 0;
    try {
      if (!pullOnly) {
        final q = _db.select(_db.insurancePolicies);
        if (lastSync != null) q.where((t) => t.updatedAt.isBiggerThanValue(lastSync));
        final localRows = await q.get();

        if (localRows.isNotEmpty) {
          final payload = localRows.map((p) => {
            'id': p.id,
            'user_id': userId,
            'policy_name': p.policyName,
            'insurance_type': p.insuranceType,
            'sum_insured_satang': p.sumInsuredSatang,
            'medical_coverage_satang': p.medicalCoverageSatang,
            'annual_premium_satang': p.annualPremiumSatang,
            'due_date': p.dueDate?.toUtc().toIso8601String(),
            'total_periods': p.totalPeriods,
            'payment_due_day': p.paymentDueDay,
            'payment_due_month': p.paymentDueMonth,
            'note': p.note,
            'sync_version': p.syncVersion,
            'created_at': p.createdAt.toUtc().toIso8601String(),
            'updated_at': p.updatedAt.toUtc().toIso8601String(),
            'deleted_at': p.deletedAt?.toUtc().toIso8601String(),
          }).toList();
          await _upsertUserScopedRows('insurance_policies', payload);
        }
      }

      if (pushOnly) return 0;

      final pullLastSync = fullSafePull ? null : lastSync;
      final cloudRows =
          await _fetchAllCloudRows('insurance_policies', userId, updatedAfter: pullLastSync);

      if (cloudRows.isNotEmpty) {
        final existingRows = await _db.select(_db.insurancePolicies).get();
        final existingUpdated = {for (final r in existingRows) r.id: r.updatedAt};

        await _db.batch((batch) {
          for (final r in cloudRows) {
            final row = r as Map<String, dynamic>;
            final id = row['id'] as String;
            final cloudUpdated = DateTime.parse(row['updated_at'] as String).toLocal();
            final localUpdated = existingUpdated[id];
            if (localUpdated != null && !cloudUpdated.isAfter(localUpdated)) continue;

            pulled++;
            batch.insert(
              _db.insurancePolicies,
              InsurancePoliciesCompanion(
                id: Value(id),
                policyName: Value(row['policy_name'] as String),
                insuranceType: Value(row['insurance_type'] as String),
                sumInsuredSatang: Value((row['sum_insured_satang'] as num?)?.toInt() ?? 0),
                medicalCoverageSatang: Value((row['medical_coverage_satang'] as num?)?.toInt() ?? 0),
                annualPremiumSatang: Value((row['annual_premium_satang'] as num?)?.toInt() ?? 0),
                dueDate: Value(row['due_date'] != null ? DateTime.parse(row['due_date'] as String).toLocal() : null),
                totalPeriods: Value(row['total_periods'] as int? ?? 1),
                paymentDueDay: Value(row['payment_due_day'] as int?),
                paymentDueMonth: Value(row['payment_due_month'] as int?),
                note: Value(row['note'] as String?),
                syncVersion: Value((row['sync_version'] as num?)?.toInt() ?? 1),
                createdAt: Value(DateTime.parse(row['created_at'] as String).toLocal()),
                updatedAt: Value(cloudUpdated),
                deletedAt: Value(row['deleted_at'] != null ? DateTime.parse(row['deleted_at'] as String).toLocal() : null),
              ),
              mode: InsertMode.insertOrReplace,
            );
          }
        });
      }
    } catch (e) {
      debugPrint('[Sync] Insurance sync info: $e');
      if (pushOnly && !isMissingCloudTableError(e)) rethrow;
    }
    return pulled;
  }

  // ─── 5. Liabilities (Debts) ─────────────────────────────────────────────────

  Future<int> _syncLiabilities(
    String userId,
    DateTime? lastSync, {
    bool pushOnly = false,
    bool pullOnly = false,
    bool fullSafePull = false,
  }) async {
    int pulled = 0;
    try {
      if (!pullOnly) {
        final q = _db.select(_db.liabilities);
        if (lastSync != null) q.where((t) => t.updatedAt.isBiggerThanValue(lastSync));
        final localRows = await q.get();

        if (localRows.isNotEmpty) {
          final payload = localRows.map((l) => {
            'id': l.id,
            'user_id': userId,
            'name': l.name,
            'liability_type': l.liabilityType,
            'remaining_principal_satang': l.remainingPrincipalSatang,
            'monthly_payment_satang': l.monthlyPaymentSatang,
            'interest_rate_percent': l.interestRatePercent,
            'is_short_term': l.isShortTerm,
            'linked_account_id': l.linkedAccountId,
            'note': l.note,
            'sync_version': l.syncVersion,
            'created_at': l.createdAt.toUtc().toIso8601String(),
            'updated_at': l.updatedAt.toUtc().toIso8601String(),
            'deleted_at': l.deletedAt?.toUtc().toIso8601String(),
          }).toList();
          await _upsertUserScopedRows('liabilities', payload);
        }
      }

      if (pushOnly) return 0;

      final pullLastSync = fullSafePull ? null : lastSync;
      final cloudRows = await _fetchAllCloudRows('liabilities', userId, updatedAfter: pullLastSync);

      if (cloudRows.isNotEmpty) {
        final existingRows = await _db.select(_db.liabilities).get();
        final existingUpdated = {for (final r in existingRows) r.id: r.updatedAt};

        await _db.batch((batch) {
          for (final r in cloudRows) {
            final row = r as Map<String, dynamic>;
            final id = row['id'] as String;
            final cloudUpdated = DateTime.parse(row['updated_at'] as String).toLocal();
            final localUpdated = existingUpdated[id];
            if (localUpdated != null && !cloudUpdated.isAfter(localUpdated)) continue;

            pulled++;
            batch.insert(
              _db.liabilities,
              LiabilitiesCompanion(
                id: Value(id),
                name: Value(row['name'] as String),
                liabilityType: Value(row['liability_type'] as String),
                remainingPrincipalSatang: Value((row['remaining_principal_satang'] as num?)?.toInt() ?? 0),
                monthlyPaymentSatang: Value((row['monthly_payment_satang'] as num?)?.toInt() ?? 0),
                interestRatePercent: Value(row['interest_rate_percent'] as String? ?? '0.000000'),
                isShortTerm: Value(row['is_short_term'] as bool? ?? false),
                linkedAccountId: Value(row['linked_account_id'] as String?),
                note: Value(row['note'] as String?),
                syncVersion: Value((row['sync_version'] as num?)?.toInt() ?? 1),
                createdAt: Value(DateTime.parse(row['created_at'] as String).toLocal()),
                updatedAt: Value(cloudUpdated),
                deletedAt: Value(row['deleted_at'] != null ? DateTime.parse(row['deleted_at'] as String).toLocal() : null),
              ),
              mode: InsertMode.insertOrReplace,
            );
          }
        });
      }
    } catch (e) {
      debugPrint('[Sync] Liabilities sync info: $e');
      if (pushOnly && !isMissingCloudTableError(e)) rethrow;
    }
    return pulled;
  }

  // ─── 6. Budgets ─────────────────────────────────────────────────────────────

  Future<int> _syncBudgets(
    String userId,
    DateTime? lastSync, {
    bool pushOnly = false,
    bool pullOnly = false,
    bool fullSafePull = false,
  }) async {
    int pulled = 0;
    try {
      if (!pullOnly) {
        final q = _db.select(_db.budgets);
        if (lastSync != null) q.where((t) => t.updatedAt.isBiggerThanValue(lastSync));
        final localRows = await q.get();

        if (localRows.isNotEmpty) {
          final payload = localRows.map((b) => {
            'id': b.id,
            'user_id': userId,
            'category_id': b.categoryId,
            'limit_satang': b.limitSatang,
            'created_at': b.createdAt.toUtc().toIso8601String(),
            'updated_at': b.updatedAt.toUtc().toIso8601String(),
            'deleted_at': b.deletedAt?.toUtc().toIso8601String(),
          }).toList();
          await _upsertUserScopedRows('budgets', payload);
        }
      }

      if (pushOnly) return 0;

      final pullLastSync = fullSafePull ? null : lastSync;
      final cloudRows = await _fetchAllCloudRows('budgets', userId, updatedAfter: pullLastSync);

      if (cloudRows.isNotEmpty) {
        final validCategoryIds = (await (_db.selectOnly(_db.categories)..addColumns([_db.categories.id])).get())
            .map((r) => r.read(_db.categories.id)!)
            .toSet();
        final existingRows = await _db.select(_db.budgets).get();
        final existingUpdated = {for (final r in existingRows) r.id: r.updatedAt};

        await _db.batch((batch) {
          for (final r in cloudRows) {
            final row = r as Map<String, dynamic>;
            final catId = row['category_id'] as String;
            if (!validCategoryIds.contains(catId)) continue;

            final id = row['id'] as String;
            final cloudUpdated = DateTime.parse(row['updated_at'] as String).toLocal();
            final localUpdated = existingUpdated[id];
            if (localUpdated != null && !cloudUpdated.isAfter(localUpdated)) continue;

            pulled++;
            batch.insert(
              _db.budgets,
              BudgetsCompanion(
                id: Value(id),
                categoryId: Value(catId),
                limitSatang: Value((row['limit_satang'] as num).toInt()),
                isActive: Value(row['is_active'] as bool? ?? true),
                createdAt: Value(DateTime.parse(row['created_at'] as String).toLocal()),
                updatedAt: Value(cloudUpdated),
                deletedAt: Value(row['deleted_at'] != null ? DateTime.parse(row['deleted_at'] as String).toLocal() : null),
              ),
              mode: InsertMode.insertOrReplace,
            );
          }
        });
      }
    } catch (e) {
      debugPrint('[Sync] Budgets sync info: $e');
      if (pushOnly && !isMissingCloudTableError(e)) rethrow;
    }
    return pulled;
  }

  // ─── 7. Recurring Rules ─────────────────────────────────────────────────────

  static String? _encodeRuleNoteWithMeta(String? note, int? dayOfMonth) {
    if (dayOfMonth == null) return note;
    final base = (note ?? '').trim();
    if (base.contains('[dom:') || base.contains('[day_of_month:')) return base;
    return base.isEmpty ? '[dom:$dayOfMonth]' : '$base [dom:$dayOfMonth]';
  }

  static String _formatLocalYmd(DateTime d) {
    final local = d.toLocal();
    return '${local.year.toString().padLeft(4, '0')}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
  }

  static DateTime? _parseCloudDatePreservingCalendarDay(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final ymdMatch = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(trimmed);
    if (ymdMatch != null) {
      final y = int.parse(ymdMatch.group(1)!);
      final m = int.parse(ymdMatch.group(2)!);
      final d = int.parse(ymdMatch.group(3)!);
      return DateTime(y, m, d, 9, 0);
    }
    return DateTime.parse(trimmed).toLocal();
  }

  static String? _stripSyncMetaFromNote(String? note) {
    if (note == null) return null;
    final cleaned = note
        .replaceAll(RegExp(r'\s*\[sync_(?:next|auto|int|last|end|dest|cur):[^\]]*\]'), '')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();
    return cleaned.isEmpty ? null : cleaned;
  }

  static String? _encodeRuleNoteWithSyncMeta(RecurringRule r) {
    final baseWithDom = _encodeRuleNoteWithMeta(_stripSyncMetaFromNote(r.note), r.dayOfMonth) ?? '';
    final tags = <String>[
      if (baseWithDom.isNotEmpty) baseWithDom,
      '[sync_next:${_formatLocalYmd(r.nextRunDate)}]',
      '[sync_auto:${r.autoPost ? 1 : 0}]',
      if (r.intervalUnits != 1) '[sync_int:${r.intervalUnits}]',
      if (r.lastPostedDate != null) '[sync_last:${_formatLocalYmd(r.lastPostedDate!)}]',
      if (r.endDate != null) '[sync_end:${_formatLocalYmd(r.endDate!)}]',
      if (r.destinationAccountId != null && r.destinationAccountId!.isNotEmpty)
        '[sync_dest:${r.destinationAccountId}]',
      if (r.currencyCode != 'THB') '[sync_cur:${r.currencyCode}]',
    ];
    return tags.join(' ').trim();
  }

  static List<List<Map<String, dynamic>>> buildRecurringRuleUpsertCandidates(
    List<RecurringRule> localRows,
    String userId,
  ) {
    // Candidate 0: Standard v2 supabase_schema.sql
    final standardV2 = localRows.map((r) => {
      'id': r.id,
      'user_id': userId,
      'title': r.title,
      'transaction_type': r.transactionType,
      'source_account_id': r.sourceAccountId,
      'destination_account_id': r.destinationAccountId,
      'category_id': r.categoryId,
      'amount_satang': r.amountSatang,
      'currency_code': r.currencyCode,
      'frequency': r.frequency,
      'day_of_month': r.dayOfMonth,
      'next_run_date': r.nextRunDate.toUtc().toIso8601String(),
      'end_date': r.endDate?.toUtc().toIso8601String(),
      'is_active': r.isActive,
      'interval_units': r.intervalUnits,
      'auto_post': r.autoPost,
      'last_posted_date': r.lastPostedDate?.toUtc().toIso8601String(),
      'note': _encodeRuleNoteWithMeta(_stripSyncMetaFromNote(r.note), r.dayOfMonth),
      'sync_version': 1,
      'created_at': r.createdAt.toUtc().toIso8601String(),
      'updated_at': r.updatedAt.toUtc().toIso8601String(),
      'deleted_at': r.deletedAt?.toUtc().toIso8601String(),
    }).toList();

    // Candidate 1: Original v1 live Supabase schema (name, account_id, next_due_date)
    final originalV1 = localRows.map((r) => {
      'id': r.id,
      'user_id': userId,
      'name': r.title,
      'account_id': r.sourceAccountId,
      'category_id': r.categoryId,
      'transaction_type': r.transactionType,
      'amount_satang': r.amountSatang,
      'frequency': r.frequency,
      'next_due_date': _formatLocalYmd(r.nextRunDate),
      'note': _encodeRuleNoteWithSyncMeta(r),
      'is_active': r.isActive,
      'sync_version': 1,
      'created_at': r.createdAt.toUtc().toIso8601String(),
      'updated_at': r.updatedAt.toUtc().toIso8601String(),
      'deleted_at': r.deletedAt?.toUtc().toIso8601String(),
    }).toList();

    // Candidate 2: Hybrid v2 + v1 full
    final hybridFull = List<Map<String, dynamic>>.generate(localRows.length, (i) {
      final r = localRows[i];
      return {
        ...standardV2[i],
        'name': r.title,
        'account_id': r.sourceAccountId,
        'next_due_date': _formatLocalYmd(r.nextRunDate),
      };
    });

    // Candidate 3: Minimal v1 without sync_version
    final minimalV1 = originalV1.map((m) {
      final copy = Map<String, dynamic>.from(m);
      copy.remove('sync_version');
      return copy;
    }).toList();

    return [standardV2, originalV1, hybridFull, minimalV1];
  }

  static RecurringRulesCompanion parseRecurringRuleFromCloud(
    Map<String, dynamic> row, {
    RecurringRule? local,
    DateTime? nowOverride,
  }) {
    final id = row['id'] as String;
    final now = nowOverride ?? DateTime.now();
    final cloudUpdatedAt = row['updated_at'] != null
        ? DateTime.parse(row['updated_at'] as String).toLocal()
        : (local?.updatedAt ?? now);
    final freq = row['frequency'] as String? ?? (local?.frequency ?? 'monthly');

    final rawNote = row['note'] as String?;
    final noteForMeta = rawNote ?? local?.note ?? '';

    int? dayOfMonth = (row['day_of_month'] as num?)?.toInt() ?? local?.dayOfMonth;
    if (dayOfMonth == null && noteForMeta.isNotEmpty) {
      final domMatch = RegExp(r'\[(?:dom|day_of_month):(\d+)\]').firstMatch(noteForMeta);
      if (domMatch != null) {
        dayOfMonth = int.tryParse(domMatch.group(1)!);
      }
    }

    int? metaInt;
    final intMatch = RegExp(r'\[sync_int:(\d+)\]').firstMatch(noteForMeta);
    if (intMatch != null) metaInt = int.tryParse(intMatch.group(1)!);
    final interval = (row['interval_units'] as num?)?.toInt() ?? metaInt ?? (local?.intervalUnits ?? 1);

    bool? metaAuto;
    final autoMatch = RegExp(r'\[sync_auto:([01])\]').firstMatch(noteForMeta);
    if (autoMatch != null) metaAuto = autoMatch.group(1) == '1';
    final autoPost = row['auto_post'] as bool? ?? metaAuto ?? (local?.autoPost ?? true);

    String? metaNextYmd;
    final nextMatch = RegExp(r'\[sync_next:(\d{4}-\d{2}-\d{2})\]').firstMatch(noteForMeta);
    if (nextMatch != null) metaNextYmd = nextMatch.group(1);

    String? metaLastYmd;
    final lastMatch = RegExp(r'\[sync_last:(\d{4}-\d{2}-\d{2})\]').firstMatch(noteForMeta);
    if (lastMatch != null) metaLastYmd = lastMatch.group(1);

    String? metaEndYmd;
    final endMatch = RegExp(r'\[sync_end:(\d{4}-\d{2}-\d{2})\]').firstMatch(noteForMeta);
    if (endMatch != null) metaEndYmd = endMatch.group(1);

    String? metaDest;
    final destMatch = RegExp(r'\[sync_dest:([^\]]+)\]').firstMatch(noteForMeta);
    if (destMatch != null) metaDest = destMatch.group(1);

    String? metaCur;
    final curMatch = RegExp(r'\[sync_cur:([^\]]+)\]').firstMatch(noteForMeta);
    if (curMatch != null) metaCur = curMatch.group(1);

    final parsedCloudNext =
        _parseCloudDatePreservingCalendarDay(row['next_run_date'] as String?) ??
            _parseCloudDatePreservingCalendarDay(row['next_due_date'] as String?) ??
            _parseCloudDatePreservingCalendarDay(metaNextYmd);

    final DateTime nextRun;
    if (parsedCloudNext != null) {
      nextRun = RecurringEngine.alignToScheduledDay(
        date: parsedCloudNext,
        frequency: freq,
        dayOfMonth: dayOfMonth,
      );
    } else if (local != null) {
      nextRun = RecurringEngine.alignToScheduledDay(
        date: local.nextRunDate,
        frequency: freq,
        dayOfMonth: dayOfMonth,
      );
    } else {
      nextRun = RecurringEngine.getUpcomingRunDate(
        fromDate: now,
        frequency: freq,
        intervalUnits: interval,
        dayOfMonth: dayOfMonth,
      );
    }

    final DateTime? lastPosted =
        _parseCloudDatePreservingCalendarDay(row['last_posted_date'] as String?) ??
            _parseCloudDatePreservingCalendarDay(metaLastYmd) ??
            local?.lastPostedDate;

    final DateTime? endDate =
        _parseCloudDatePreservingCalendarDay(row['end_date'] as String?) ??
            _parseCloudDatePreservingCalendarDay(metaEndYmd) ??
            local?.endDate;

    final cleanedNote = _stripSyncMetaFromNote(rawNote);

    return RecurringRulesCompanion(
      id: Value(id),
      title: Value(row['title'] as String? ?? row['name'] as String? ?? (local?.title ?? '')),
      transactionType: Value(row['transaction_type'] as String? ?? (local?.transactionType ?? 'expense')),
      sourceAccountId: Value(
        row['source_account_id'] as String? ??
            row['account_id'] as String? ??
            (local?.sourceAccountId ?? ''),
      ),
      destinationAccountId: Value(
        row['destination_account_id'] as String? ?? metaDest ?? local?.destinationAccountId,
      ),
      categoryId: Value(row['category_id'] as String? ?? local?.categoryId),
      amountSatang: Value((row['amount_satang'] as num?)?.toInt() ?? (local?.amountSatang ?? 0)),
      currencyCode: Value(row['currency_code'] as String? ?? metaCur ?? (local?.currencyCode ?? 'THB')),
      frequency: Value(freq),
      dayOfMonth: Value(dayOfMonth),
      nextRunDate: Value(nextRun),
      endDate: Value(endDate),
      isActive: Value(row['is_active'] as bool? ?? (local?.isActive ?? true)),
      intervalUnits: Value(interval),
      autoPost: Value(autoPost),
      lastPostedDate: Value(lastPosted),
      note: Value(rawNote != null ? cleanedNote : local?.note),
      createdAt: Value(
        row['created_at'] != null
            ? DateTime.parse(row['created_at'] as String).toLocal()
            : (local?.createdAt ?? cloudUpdatedAt),
      ),
      updatedAt: Value(cloudUpdatedAt),
      deletedAt: Value(
        row['deleted_at'] != null
            ? DateTime.parse(row['deleted_at'] as String).toLocal()
            : null,
      ),
    );
  }

  Future<int> _syncRecurring(
    String userId,
    DateTime? lastSync, {
    bool pushOnly = false,
    bool pullOnly = false,
    bool fullSafePull = false,
    bool activeOnly = false,
    bool pruneStaleCloudRows = false,
    bool throwOnPushError = false,
  }) async {
    int pulled = 0;
    try {
      if (!pullOnly) {
        final q = _db.select(_db.recurringRules);
        if (activeOnly) q.where((t) => t.deletedAt.isNull());
        if (lastSync != null) q.where((t) => t.updatedAt.isBiggerThanValue(lastSync));
        final localRows = await q.get();

        bool uploaded = localRows.isEmpty;
        Object? lastError;

        if (localRows.isNotEmpty) {
          final candidates = buildRecurringRuleUpsertCandidates(localRows, userId);
          for (final payload in candidates) {
            try {
              await _upsertUserScopedRows('recurring_rules', payload);
              uploaded = true;
              break;
            } catch (e) {
              lastError = e;
            }
          }

          // Dynamic PGRST204 column stripper fallback for partially migrated Supabase schemas
          if (!uploaded && lastError != null) {
            final errStr = lastError.toString();
            final colRegex = RegExp(r"Could not find the '([^']+)' column");
            if (colRegex.hasMatch(errStr)) {
              final missingFirst = colRegex.firstMatch(errStr)!.group(1)!;
              final baseIndex = (missingFirst == 'name' || missingFirst == 'account_id') ? 0 : 1;
              final dynamicPayload = candidates[baseIndex]
                  .map((m) => Map<String, dynamic>.from(m))
                  .toList();
              var currentErr = errStr;
              for (int attempt = 0; attempt < 12; attempt++) {
                final match = colRegex.firstMatch(currentErr);
                if (match == null) break;
                final colToStrip = match.group(1)!;
                for (final rowMap in dynamicPayload) {
                  rowMap.remove(colToStrip);
                }
                try {
                  await _upsertUserScopedRows('recurring_rules', dynamicPayload);
                  uploaded = true;
                  break;
                } catch (e) {
                  lastError = e;
                  currentErr = e.toString();
                }
              }
            }
          }

          if (!uploaded && lastError != null) {
            debugPrint('[Sync] Recurring rules upsert failed across all schema candidates: $lastError');
            if (throwOnPushError) throw lastError;
          }
        }

        // Safe Upsert-Then-Prune: only remove stale cloud rules AFTER local rules are safely uploaded
        if (pruneStaleCloudRows && uploaded) {
          final activeIds = localRows.map((r) => r.id).toSet();
          await _pruneStaleCloudRows('recurring_rules', userId, activeIds);
        }
      }

      if (pushOnly) return 0;

      final pullLastSync = fullSafePull ? null : lastSync;
      final cloudRows =
          await _fetchAllCloudRows('recurring_rules', userId, updatedAfter: pullLastSync);

      if (cloudRows.isNotEmpty) {
        final existingLocalRules = await _db.select(_db.recurringRules).get();
        final localMap = {for (final r in existingLocalRules) r.id: r};

        await _db.batch((batch) {
          for (final r in cloudRows) {
            final row = r as Map<String, dynamic>;
            final id = row['id'] as String;
            final local = localMap[id];
            final cloudUpdatedAt = DateTime.parse(row['updated_at'] as String).toLocal();

            // Conflict check: if local is newer or equal, keep local state
            if (local != null && !cloudUpdatedAt.isAfter(local.updatedAt)) {
              continue;
            }
            pulled++;

            batch.insert(
              _db.recurringRules,
              parseRecurringRuleFromCloud(row, local: local),
              mode: InsertMode.insertOrReplace,
            );
          }
        });
      }
    } catch (e) {
      debugPrint('[Sync] Recurring rules sync info: $e');
      if (throwOnPushError) rethrow;
    }
    return pulled;
  }

  // ─── 8. Projects ────────────────────────────────────────────────────────────

  Future<int> _syncProjects(
    String userId,
    DateTime? lastSync, {
    bool pushOnly = false,
    bool pullOnly = false,
    bool fullSafePull = false,
  }) async {
    int pulled = 0;
    try {
      if (!pullOnly) {
        final q = _db.select(_db.projects);
        if (lastSync != null) q.where((p) => p.updatedAt.isBiggerThanValue(lastSync));
        final localRows = await q.get();

        if (localRows.isNotEmpty) {
          final payload = localRows.where((p) => !p.id.startsWith('__')).map((p) => {
            'id': p.id,
            'user_id': userId,
            'name': p.name,
            'description': p.description,
            'target_budget_satang': p.targetBudgetSatang,
            'start_date': p.startDate.toUtc().toIso8601String(),
            'end_date': p.endDate.toUtc().toIso8601String(),
            'icon': p.icon,
            'color': p.color,
            'is_active': p.isActive,
            'sync_version': p.syncVersion,
            'created_at': p.createdAt.toUtc().toIso8601String(),
            'updated_at': p.updatedAt.toUtc().toIso8601String(),
            'deleted_at': p.deletedAt?.toUtc().toIso8601String(),
          }).toList();
          if (payload.isNotEmpty) {
            await _upsertWithOptionalColumnFallback(
              tableName: 'projects',
              payload: payload,
              optionalColumns: const [
                'target_budget_satang',
                'icon',
                'color',
                'is_active',
                'sync_version',
                'deleted_at',
              ],
              chunkSize: 25,
            );
          }
        }
      }

      if (pushOnly) return 0;

      final pullLastSync = fullSafePull ? null : lastSync;
      final cloudRows = await _fetchAllCloudRows('projects', userId, updatedAfter: pullLastSync);

      if (cloudRows.isNotEmpty) {
        final existingRows = await _db.select(_db.projects).get();
        final existingUpdated = {for (final r in existingRows) r.id: r.updatedAt};

        await _db.batch((batch) {
          for (final r in cloudRows) {
            final row = r as Map<String, dynamic>;
            final rowId = row['id'] as String?;
            if (rowId == null || rowId.startsWith('__')) continue;

            final cloudUpdated = DateTime.parse(row['updated_at'] as String).toLocal();
            final localUpdated = existingUpdated[rowId];
            if (localUpdated != null && !cloudUpdated.isAfter(localUpdated)) continue;

            pulled++;
            batch.insert(
              _db.projects,
              ProjectsCompanion(
                id: Value(rowId),
                name: Value(row['name'] as String),
                description: Value(row['description'] as String?),
                targetBudgetSatang: Value((row['target_budget_satang'] as num?)?.toInt() ?? 0),
                startDate: Value(row['start_date'] != null ? DateTime.parse(row['start_date'] as String).toLocal() : DateTime.now()),
                endDate: Value(row['end_date'] != null ? DateTime.parse(row['end_date'] as String).toLocal() : DateTime.now()),
                icon: Value(row['icon'] as String?),
                color: Value(row['color'] as String?),
                isActive: Value(row['is_active'] as bool? ?? true),
                syncVersion: Value((row['sync_version'] as num?)?.toInt() ?? 1),
                createdAt: Value(DateTime.parse(row['created_at'] as String).toLocal()),
                updatedAt: Value(cloudUpdated),
                deletedAt: Value(row['deleted_at'] != null ? DateTime.parse(row['deleted_at'] as String).toLocal() : null),
              ),
              mode: InsertMode.insertOrReplace,
            );
          }
        });
      }
    } catch (e) {
      debugPrint('[Sync] _syncProjects info (cloud table may not be provisioned): $e');
      if (pushOnly && !isMissingCloudTableError(e)) rethrow;
    }
    return pulled;
  }

  // ─── 9. Credit Card Installments ────────────────────────────────────────────

  Future<int> _syncCreditCardInstallments(
    String userId,
    DateTime? lastSync, {
    bool pushOnly = false,
    bool pullOnly = false,
    bool fullSafePull = false,
    Set<String>? missingCloudTables,
  }) async {
    int pulled = 0;
    try {
      if (!pullOnly) {
        final q = _db.select(_db.creditCardInstallments);
        if (lastSync != null) q.where((i) => i.updatedAt.isBiggerThanValue(lastSync));
        final localRows = await q.get();

        if (localRows.isNotEmpty) {
          final payload = localRows.map((i) => {
            'id': i.id,
            'user_id': userId,
            'transaction_id': i.transactionId,
            'account_id': i.accountId,
            'total_amount_satang': i.totalAmountSatang,
            'monthly_amount_satang': i.monthlyAmountSatang,
            'total_tenor_months': i.totalTenorMonths,
            'remaining_tenor_months': i.remainingTenorMonths,
            'start_date': i.startDate.toUtc().toIso8601String(),
            'created_at': i.createdAt.toUtc().toIso8601String(),
            'updated_at': i.updatedAt.toUtc().toIso8601String(),
            'deleted_at': i.deletedAt?.toUtc().toIso8601String(),
          }).toList();
          await _upsertUserScopedRows('credit_card_installments', payload);
        }
      }

      if (pushOnly) return 0;

      final pullLastSync = fullSafePull ? null : lastSync;
      final cloudRows = await _fetchAllCloudRows(
        'credit_card_installments',
        userId,
        updatedAfter: pullLastSync,
      );

      if (cloudRows.isNotEmpty) {
        final validAccountIds = (await (_db.selectOnly(_db.accounts)..addColumns([_db.accounts.id])).get())
            .map((r) => r.read(_db.accounts.id)!)
            .toSet();
        final validTxIds = (await (_db.selectOnly(_db.transactions)..addColumns([_db.transactions.id])).get())
            .map((r) => r.read(_db.transactions.id)!)
            .toSet();
        final existingRows = await _db.select(_db.creditCardInstallments).get();
        final existingUpdated = {for (final r in existingRows) r.id: r.updatedAt};

        await _db.batch((batch) {
          for (final r in cloudRows) {
            final row = r as Map<String, dynamic>;
            final txId = row['transaction_id'] as String;
            final accId = row['account_id'] as String;
            if (!validTxIds.contains(txId) || !validAccountIds.contains(accId)) continue;

            final id = row['id'] as String;
            final cloudUpdated = DateTime.parse(row['updated_at'] as String).toLocal();
            final localUpdated = existingUpdated[id];
            if (localUpdated != null && !cloudUpdated.isAfter(localUpdated)) continue;

            pulled++;
            batch.insert(
              _db.creditCardInstallments,
              CreditCardInstallmentsCompanion(
                id: Value(id),
                transactionId: Value(txId),
                accountId: Value(accId),
                totalAmountSatang: Value((row['total_amount_satang'] as num).toInt()),
                monthlyAmountSatang: Value((row['monthly_amount_satang'] as num).toInt()),
                totalTenorMonths: Value((row['total_tenor_months'] as num).toInt()),
                remainingTenorMonths: Value((row['remaining_tenor_months'] as num).toInt()),
                startDate: Value(DateTime.parse(row['start_date'] as String).toLocal()),
                createdAt: Value(DateTime.parse(row['created_at'] as String).toLocal()),
                updatedAt: Value(cloudUpdated),
                deletedAt: Value(row['deleted_at'] != null ? DateTime.parse(row['deleted_at'] as String).toLocal() : null),
              ),
              mode: InsertMode.insertOrReplace,
            );
          }
        });
      }
    } catch (e) {
      _recordIfMissingTable(e, 'credit_card_installments', missingCloudTables);
      debugPrint('[Sync] _syncCreditCardInstallments info (cloud table may not be provisioned): $e');
      if (pushOnly && !isMissingCloudTableError(e)) rethrow;
    }
    return pulled;
  }

  // ─── 10. Transactions ────────────────────────────────────────────────────────

  Future<int> _insertPulledTransactionsSafely(
    List<dynamic> rows, {
    bool checkLocalUpdatedAt = true,
  }) async {
    if (rows.isEmpty) return 0;

    final validAccountIds = (await (_db.selectOnly(_db.accounts)..addColumns([_db.accounts.id])).get())
        .map((r) => r.read(_db.accounts.id)!)
        .toSet();
    final validCategoryIds = (await (_db.selectOnly(_db.categories)..addColumns([_db.categories.id])).get())
        .map((r) => r.read(_db.categories.id)!)
        .toSet();
    final validAssetIds = (await (_db.selectOnly(_db.assets)..addColumns([_db.assets.id])).get())
        .map((r) => r.read(_db.assets.id)!)
        .toSet();
    final validBatchIds = (await (_db.selectOnly(_db.importBatches)..addColumns([_db.importBatches.id])).get())
        .map((r) => r.read(_db.importBatches.id)!)
        .toSet();
    final validCurrencies = (await (_db.selectOnly(_db.currencies)..addColumns([_db.currencies.code])).get())
        .map((r) => r.read(_db.currencies.code)!)
        .toSet();

    final localUpdatedAt = <String, DateTime>{};
    if (checkLocalUpdatedAt) {
      final pageIds = rows.map((r) => (r as Map<String, dynamic>)['id'] as String).toList();
      for (var i = 0; i < pageIds.length; i += 500) {
        final ids = pageIds.sublist(i, math.min(i + 500, pageIds.length));
        final localRows = await (_db.select(_db.transactions)..where((t) => t.id.isIn(ids))).get();
        for (final r in localRows) {
          localUpdatedAt[r.id] = r.updatedAt;
        }
      }
    }

    int inserted = 0;
    await _db.batch((batch) {
      for (final r in rows) {
        final map = r as Map<String, dynamic>;
        if (checkLocalUpdatedAt) {
          final localTs = localUpdatedAt[map['id'] as String];
          if (localTs != null && !DateTime.parse(map['updated_at'] as String).toLocal().isAfter(localTs)) {
            continue;
          }
        }
        final sanitizedMap = sanitizeTransactionForeignKeys(
          map,
          validAccountIds: validAccountIds,
          validCategoryIds: validCategoryIds,
          validAssetIds: validAssetIds,
          validBatchIds: validBatchIds,
          validCurrencies: validCurrencies,
        );
        inserted++;
        batch.insert(
          _db.transactions,
          _rowToTxCompanion(sanitizedMap),
          mode: InsertMode.insertOrReplace,
        );
      }
    });
    return inserted;
  }

  /// Reconciles all transactions between local SQLite and Supabase by comparing
  /// lightweight `(id, updated_at, deleted_at)` manifests. Recovers missing older
  /// items in either direction without overwriting newer edits or resurrecting deletions.
  Future<({int pushed, int pulled})> _reconcileTransactionsWithCloud(String userId) async {
    final cloudManifest = <String, TransactionManifestEntry>{};
    const pageSize = 1000;
    int offset = 0;

    while (true) {
      final page = await _supabase
          .from('transactions')
          .select('id, updated_at, deleted_at')
          .eq('user_id', userId)
          .order('id', ascending: true)
          .range(offset, offset + pageSize - 1) as List<dynamic>;
      if (page.isEmpty) break;

      for (final raw in page) {
        final row = raw as Map<String, dynamic>;
        final id = row['id'] as String?;
        final updatedStr = row['updated_at'] as String?;
        if (id == null || updatedStr == null) continue;
        final deletedStr = row['deleted_at'] as String?;
        cloudManifest[id] = TransactionManifestEntry(
          updatedAt: DateTime.parse(updatedStr).toLocal(),
          deletedAt: deletedStr != null ? DateTime.parse(deletedStr).toLocal() : null,
        );
      }

      if (page.length < pageSize) break;
      offset += pageSize;
    }

    final localManifestRows = await (_db.selectOnly(_db.transactions)
          ..addColumns([
            _db.transactions.id,
            _db.transactions.updatedAt,
            _db.transactions.deletedAt,
          ]))
        .get();
    final localManifest = <String, TransactionManifestEntry>{};
    for (final row in localManifestRows) {
      final id = row.read(_db.transactions.id);
      final updatedAt = row.read(_db.transactions.updatedAt);
      if (id == null || updatedAt == null) continue;
      localManifest[id] = TransactionManifestEntry(
        updatedAt: updatedAt,
        deletedAt: row.read(_db.transactions.deletedAt),
      );
    }

    final plan = computeTransactionReconciliationPlan(
      localManifest: localManifest,
      cloudManifest: cloudManifest,
    );

    int pushed = 0;
    int pulled = 0;
    const chunkSize = 150;

    for (var i = 0; i < plan.idsToPush.length; i += chunkSize) {
      final chunk = plan.idsToPush.sublist(i, math.min(i + chunkSize, plan.idsToPush.length));
      final localRows = await (_db.select(_db.transactions)..where((t) => t.id.isIn(chunk))).get();
      if (localRows.isNotEmpty) {
        final payload = localRows.map((tx) => _txToJson(tx, userId)).toList();
        await _upsertTransactionsPayload(payload);
        pushed += localRows.length;
      }
    }

    for (var i = 0; i < plan.idsToPull.length; i += chunkSize) {
      final chunk = plan.idsToPull.sublist(i, math.min(i + chunkSize, plan.idsToPull.length));
      final cloudRows = await _supabase
          .from('transactions')
          .select()
          .eq('user_id', userId)
          .inFilter('id', chunk) as List<dynamic>;
      if (cloudRows.isNotEmpty) {
        pulled += await _insertPulledTransactionsSafely(
          cloudRows,
          checkLocalUpdatedAt: false,
        );
      }
    }

    return (pushed: pushed, pulled: pulled);
  }

  Future<int> _syncTransactions(String userId, DateTime? lastSync, {bool pushOnly = false, bool pullOnly = false}) async {
    // 1. PUSH
    if (!pullOnly) {
      final q = _db.select(_db.transactions);
      if (lastSync != null) q.where((t) => t.updatedAt.isBiggerThanValue(lastSync));
      final localRows = await q.get();

      if (localRows.isNotEmpty) {
        const chunkSize = 200;
        for (var i = 0; i < localRows.length; i += chunkSize) {
          final chunk = localRows.sublist(i, math.min(i + chunkSize, localRows.length));
          final payload = chunk.map((tx) => _txToJson(tx, userId)).toList();
          await _upsertTransactionsPayload(payload);
        }
      }
    }

    if (pushOnly) return 0;

    // 2. PULL: with deterministic ordering, FK sanitization, and safe batch inserts
    int pulled = 0;
    int offset = 0;
    const pageSize = 1000;

    final safePullSince = computeClockSkewSafePullSince(lastSync);
    while (true) {
      var filter = _supabase.from('transactions').select().eq('user_id', userId);
      if (safePullSince != null) {
        filter = filter.gt('updated_at', safePullSince.toUtc().toIso8601String());
      }
      final query = filter.order('id', ascending: true);

      final page = await query.range(offset, offset + pageSize - 1) as List<dynamic>;
      if (page.isEmpty) break;

      pulled += await _insertPulledTransactionsSafely(page, checkLocalUpdatedAt: true);

      if (page.length < pageSize) break;
      offset += pageSize;
    }
    return pulled;
  }

  /// Upserts transactions; if the cloud schema has not yet received the
  /// recurring-link columns (phase_4_recurring_link.sql), retries without them.
  Future<void> _upsertTransactionsPayload(List<Map<String, dynamic>> payload) async {
    try {
      await _upsertUserScopedRows('transactions', payload);
    } catch (e) {
      final s = e.toString();
      if (s.contains('recurring_rule_id') || s.contains('occurrence_key') || s.contains('PGRST204')) {
        final stripped = payload.map((row) {
          final copy = Map<String, dynamic>.from(row);
          copy.remove('recurring_rule_id');
          copy.remove('occurrence_key');
          return copy;
        }).toList();
        await _upsertUserScopedRows('transactions', stripped);
      } else {
        rethrow;
      }
    }
  }

  Map<String, dynamic> _txToJson(Transaction tx, String userId) => {
        'id': tx.id,
        'user_id': userId,
        'source_account_id': tx.sourceAccountId,
        'destination_account_id': tx.destinationAccountId,
        'category_id': tx.categoryId,
        'asset_id': tx.assetId,
        'import_batch_id': tx.importBatchId,
        'transaction_type': tx.transactionType,
        'amount_original_satang': tx.amountOriginalSatang,
        'currency_code': tx.currencyCode,
        'fx_rate': tx.fxRate,
        'amount_thb_satang': tx.amountThbSatang,
        'fee_thb_satang': tx.feeThbSatang,
        'tag': tx.tag,
        'tax_category': tx.taxCategory,
        'withholding_tax_satang': tx.withholdingTaxSatang,
        'transaction_date': tx.transactionDate.toUtc().toIso8601String(),
        'work_period': tx.workPeriod,
        'expected_amount_satang': tx.expectedAmountSatang,
        'note': tx.note,
        'is_cleared': tx.isCleared,
        'recurring_rule_id': tx.recurringRuleId,
        'occurrence_key': tx.occurrenceKey,
        'sync_version': tx.syncVersion,
        'created_at': tx.createdAt.toUtc().toIso8601String(),
        'updated_at': tx.updatedAt.toUtc().toIso8601String(),
        'deleted_at': tx.deletedAt?.toUtc().toIso8601String(),
      };

  TransactionsCompanion _rowToTxCompanion(Map<String, dynamic> row) {
    final id = row['id'] as String;
    final cloudVersion = (row['sync_version'] as num?)?.toInt() ?? 1;

    return TransactionsCompanion(
      id: Value(id),
      transactionType: Value(row['transaction_type'] as String),
      sourceAccountId: Value(row['source_account_id'] as String?),
      destinationAccountId: Value(row['destination_account_id'] as String?),
      categoryId: Value(row['category_id'] as String?),
      assetId: Value(row['asset_id'] as String?),
      importBatchId: Value(row['import_batch_id'] as String?),
      amountOriginalSatang: Value((row['amount_original_satang'] as num).toInt()),
      currencyCode: Value(row['currency_code'] as String? ?? 'THB'),
      fxRate: Value(row['fx_rate'] as String? ?? '1.000000'),
      amountThbSatang: Value((row['amount_thb_satang'] as num).toInt()),
      feeThbSatang: Value((row['fee_thb_satang'] as num?)?.toInt() ?? 0),
      tag: Value(row['tag'] as String?),
      taxCategory: Value(row['tax_category'] as String?),
      withholdingTaxSatang: Value((row['withholding_tax_satang'] as num?)?.toInt() ?? 0),
      transactionDate: Value(DateTime.parse(row['transaction_date'] as String).toLocal()),
      workPeriod: Value(row['work_period'] as String?),
      expectedAmountSatang: Value((row['expected_amount_satang'] as num?)?.toInt()),
      note: Value(row['note'] as String?),
      isCleared: Value(row['is_cleared'] as bool? ?? true),
      recurringRuleId: Value(row['recurring_rule_id'] as String?),
      occurrenceKey: Value(row['occurrence_key'] as String?),
      syncVersion: Value(cloudVersion),
      createdAt: Value(DateTime.parse(row['created_at'] as String).toLocal()),
      updatedAt: Value(DateTime.parse(row['updated_at'] as String).toLocal()),
      deletedAt: Value(row['deleted_at'] != null ? DateTime.parse(row['deleted_at'] as String).toLocal() : null),
    );
  }

  // ─── 11. Investment Lots (FIFO) ─────────────────────────────────────────────

  Future<Set<String>> _getAssetIdsReferencedByActiveTransactions() async {
    final txs = await (_db.select(_db.transactions)
          ..where((t) =>
              t.deletedAt.isNull() &
              (t.tag.like('investment_buy:%') |
                  t.tag.like('investment_sell:%') |
                  t.tag.like('investment_income:%'))))
        .get();
    final ids = <String>{};
    for (final tx in txs) {
      final tag = tx.tag ?? '';
      String? extracted;
      if (tag.startsWith('investment_buy:')) {
        extracted = tag.substring('investment_buy:'.length).trim();
      } else if (tag.startsWith('investment_sell:')) {
        extracted = tag.substring('investment_sell:'.length).trim();
      } else if (tag.startsWith('investment_income:')) {
        extracted = tag.substring('investment_income:'.length).trim();
      }
      if (extracted != null && extracted.isNotEmpty) {
        ids.add(extracted);
      } else if (tx.assetId != null && tx.assetId!.isNotEmpty) {
        ids.add(tx.assetId!);
      }
    }
    return ids;
  }

  Future<bool> _hasOrphanedBuyTransactions() async {
    try {
      final activeBuyTxs = await (_db.select(_db.transactions)
            ..where((t) => t.deletedAt.isNull() & t.tag.like('investment_buy:%')))
          .get();
      if (activeBuyTxs.isEmpty) return false;
      final activeLots = await (_db.select(_db.investmentLots)..where((l) => l.deletedAt.isNull())).get();
      final lotTxIds = activeLots.map((l) => l.buyTransactionId).toSet();
      return activeBuyTxs.any((tx) => !lotTxIds.contains(tx.id));
    } catch (_) {
      return false;
    }
  }

  Future<bool> _hasOrphanedSellTransactions() async {
    try {
      final activeSellTxs = await (_db.select(_db.transactions)
            ..where((t) => t.deletedAt.isNull() & t.tag.like('investment_sell:%')))
          .get();
      if (activeSellTxs.isEmpty) return false;
      final activeSales = await (_db.select(_db.investmentSales)..where((s) => s.deletedAt.isNull())).get();
      final saleTxIds = activeSales.map((s) => s.sellTransactionId).toSet();
      return activeSellTxs.any((tx) => !saleTxIds.contains(tx.id));
    } catch (_) {
      return false;
    }
  }

  Future<int> _healAndReconcileInvestmentsAfterSync(
    String userId, {
    required bool pushFixesToCloud,
  }) async {
    final repairStart = DateTime.now().subtract(const Duration(seconds: 2));
    int repairedBuyLots = 0;
    int dedupedLots = 0;
    int dedupedSales = 0;
    int repairedSells = 0;
    int reconciledLots = 0;

    try {
      repairedBuyLots = await _db.investmentsDao.repairOrphanedBuyLotsFromTransactions();
    } catch (e) {
      debugPrint('[Sync] repairOrphanedBuyLots note: $e');
    }

    try {
      dedupedLots = (await _db.investmentsDao.deduplicateInvestmentLots()).length;
    } catch (e) {
      debugPrint('[Sync] deduplicateInvestmentLots note: $e');
    }

    try {
      dedupedSales = (await _db.investmentsDao.deduplicateInvestmentSales()).length;
    } catch (e) {
      debugPrint('[Sync] deduplicateInvestmentSales note: $e');
    }

    try {
      repairedSells = await _db.investmentsDao.repairOrphanedSellSalesFromTransactions();
    } catch (e) {
      debugPrint('[Sync] repairOrphanedSellSales note: $e');
    }

    try {
      reconciledLots = await _db.investmentsDao.reconcileLotsWithActiveSales();
    } catch (e) {
      debugPrint('[Sync] reconcileLotsWithActiveSales note: $e');
    }

    final total = repairedBuyLots + dedupedLots + dedupedSales + repairedSells + reconciledLots;
    if (pushFixesToCloud && total > 0 && _auth.isLoggedIn) {
      try {
        // Push recovered assets first so lots referencing them always satisfy cloud FK constraints
        await _syncAssets(userId, repairStart, pushOnly: true);
        await _syncInvestmentLots(userId, repairStart, pushOnly: true);
        await _syncInvestmentSales(userId, repairStart, pushOnly: true);
      } catch (e) {
        debugPrint('[Sync] Push repaired investment records note: $e');
      }
    }
    return total;
  }

  Future<int> _syncInvestmentLots(
    String userId,
    DateTime? lastSync, {
    bool pushOnly = false,
    bool pullOnly = false,
    bool fullSafePull = false,
    Set<String>? missingCloudTables,
  }) async {
    int pulled = 0;
    try {
      if (!pullOnly) {
        final q = _db.select(_db.investmentLots);
        if (lastSync != null) q.where((t) => t.updatedAt.isBiggerThanValue(lastSync));
        final localRows = (await q.get()).toList();

        // During delta sync, also upload any active local lots missing on Supabase
        // without overwriting existing cloud lots.
        if (lastSync != null) {
          try {
            final cloudLotRows =
                await _fetchAllCloudRows('investment_lots', userId, columns: 'id');
            final cloudIds = {
              for (final r in cloudLotRows) (r as Map<String, dynamic>)['id'] as String,
            };
            final queuedIds = {for (final l in localRows) l.id};
            final activeLocalLots =
                await (_db.select(_db.investmentLots)..where((l) => l.deletedAt.isNull())).get();
            for (final lot in activeLocalLots) {
              if (!queuedIds.contains(lot.id) && !cloudIds.contains(lot.id)) {
                localRows.add(lot);
              }
            }
          } catch (_) {}
        }

        if (localRows.isNotEmpty) {
          final payload = localRows.map((l) => {
            'id': l.id,
            'user_id': userId,
            'asset_id': l.assetId,
            'buy_transaction_id': l.buyTransactionId,
            'buy_date': l.buyDate.toUtc().toIso8601String(),
            'quantity': l.quantity,
            'remaining_quantity': l.remainingQuantity,
            'cost_per_unit_original_satang': l.costPerUnitOriginalSatang,
            'fx_rate': l.fxRate,
            'cost_per_unit_thb_satang': l.costPerUnitThbSatang,
            'price_per_unit_original': l.pricePerUnitOriginal,
            'price_per_unit_thb': l.pricePerUnitThb,
            'fee_thb_satang': l.feeThbSatang,
            'total_cost_thb_satang': l.totalCostThbSatang,
            'remaining_cost_thb_satang': l.remainingCostThbSatang,
            'status': l.status,
            'created_at': l.createdAt.toUtc().toIso8601String(),
            'updated_at': l.updatedAt.toUtc().toIso8601String(),
            'deleted_at': l.deletedAt?.toUtc().toIso8601String(),
          }).toList();
          try {
            await _upsertWithOptionalColumnFallback(
              tableName: 'investment_lots',
              payload: payload,
              optionalColumns: const ['price_per_unit_original', 'price_per_unit_thb'],
              chunkSize: 25,
            );
          } catch (e) {
            _recordIfMissingTable(e, 'investment_lots', missingCloudTables);
            debugPrint('[Sync] investment_lots push note: $e');
            if (pushOnly && !isMissingCloudTableError(e)) rethrow;
          }
        }
      }

      if (pushOnly) return 0;

      DateTime? effectiveLastSync = fullSafePull ? null : lastSync;
      if (effectiveLastSync != null) {
        final hasOrphanedBuys = await _hasOrphanedBuyTransactions();
        final hasOrphanedSells = await _hasOrphanedSellTransactions();
        if (shouldForceFullPullInvestmentRecords(
          hasOrphanedBuyTxs: hasOrphanedBuys,
          hasOrphanedSellTxs: hasOrphanedSells,
        )) {
          // Force full lot pull when local has investment_buy/sell transactions missing child rows
          effectiveLastSync = null;
        }
      }

      final cloudRows =
          await _fetchAllCloudRows('investment_lots', userId, updatedAfter: effectiveLastSync);

      if (cloudRows.isNotEmpty) {
        final validAssetIds = (await _db.select(_db.assets).get()).map((a) => a.id).toSet();
        final validTxIds = (await (_db.selectOnly(_db.transactions)..addColumns([_db.transactions.id])).get())
            .map((r) => r.read(_db.transactions.id)!)
            .toSet();
        final existingRows = await _db.select(_db.investmentLots).get();
        final existingUpdated = {for (final r in existingRows) r.id: r.updatedAt};

        await _db.batch((batch) {
          for (final r in cloudRows) {
            final row = r as Map<String, dynamic>;
            final assetId = row['asset_id'] as String;
            final buyTxId = row['buy_transaction_id'] as String;
            if (!validAssetIds.contains(assetId) || !validTxIds.contains(buyTxId)) continue;

            final id = row['id'] as String;
            final cloudUpdated = DateTime.parse(row['updated_at'] as String).toLocal();
            final localUpdated = existingUpdated[id];
            if (localUpdated != null && !cloudUpdated.isAfter(localUpdated)) continue;

            pulled++;
            batch.insert(
              _db.investmentLots,
              InvestmentLotsCompanion(
                id: Value(id),
                assetId: Value(assetId),
                buyTransactionId: Value(buyTxId),
                buyDate: Value(DateTime.parse(row['buy_date'] as String).toLocal()),
                quantity: Value(row['quantity'] as String),
                remainingQuantity: Value(row['remaining_quantity'] as String),
                costPerUnitOriginalSatang: Value((row['cost_per_unit_original_satang'] as num).toInt()),
                fxRate: Value(row['fx_rate'] as String? ?? '1.000000'),
                costPerUnitThbSatang: Value((row['cost_per_unit_thb_satang'] as num).toInt()),
                pricePerUnitOriginal: Value(row['price_per_unit_original'] as String?),
                pricePerUnitThb: Value(row['price_per_unit_thb'] as String?),
                feeThbSatang: Value((row['fee_thb_satang'] as num?)?.toInt() ?? 0),
                totalCostThbSatang: Value((row['total_cost_thb_satang'] as num?)?.toInt() ?? 0),
                remainingCostThbSatang: Value((row['remaining_cost_thb_satang'] as num?)?.toInt() ?? 0),
                status: Value(row['status'] as String),
                createdAt: Value(DateTime.parse(row['created_at'] as String).toLocal()),
                updatedAt: Value(cloudUpdated),
                deletedAt: Value(row['deleted_at'] != null ? DateTime.parse(row['deleted_at'] as String).toLocal() : null),
              ),
              mode: InsertMode.insertOrReplace,
            );
          }
        });
      }
    } catch (e) {
      _recordIfMissingTable(e, 'investment_lots', missingCloudTables);
      debugPrint('[Sync] _syncInvestmentLots info: $e');
      if (pushOnly && !isMissingCloudTableError(e)) rethrow;
    }
    return pulled;
  }

  // ─── 12. Investment Sales (Realized P/L) ────────────────────────────────────

  Future<int> _syncInvestmentSales(
    String userId,
    DateTime? lastSync, {
    bool pushOnly = false,
    bool pullOnly = false,
    bool fullSafePull = false,
    Set<String>? missingCloudTables,
  }) async {
    int pulled = 0;
    try {
      if (!pullOnly) {
        final q = _db.select(_db.investmentSales);
        if (lastSync != null) q.where((t) => t.updatedAt.isBiggerThanValue(lastSync));
        final localRows = (await q.get()).toList();
        final bumpUpdatedIds = <String>{};

        // Heal Supabase if a healthy device (e.g. iPad) has active sales whose
        // parent sell transaction currently has zero active sales on cloud.
        if (lastSync != null) {
          try {
            final cloudMetaRows = await _fetchAllCloudRows(
              'investment_sales',
              userId,
              columns: 'id, sell_transaction_id, deleted_at',
            );

            final cloudSaleIsDeletedById = <String, bool>{};
            final cloudActiveSellTxIds = <String>{};
            for (final raw in cloudMetaRows) {
              final row = raw as Map<String, dynamic>;
              final id = row['id'] as String?;
              final sellTxId = row['sell_transaction_id'] as String?;
              if (id == null || sellTxId == null) continue;
              final isDeleted = row['deleted_at'] != null;
              cloudSaleIsDeletedById[id] = isDeleted;
              if (!isDeleted) {
                cloudActiveSellTxIds.add(sellTxId);
              }
            }

            final activeLocalSales =
                await (_db.select(_db.investmentSales)..where((s) => s.deletedAt.isNull())).get();
            final activeSellTxs = await (_db.select(_db.transactions)
                  ..where((t) => t.deletedAt.isNull() & t.tag.like('investment_sell:%')))
                .get();
            final activeSellTxIds = {for (final tx in activeSellTxs) tx.id};
            final queuedIds = {for (final s in localRows) s.id};

            final missingOnCloud = selectMissingCloudSalesToPush(
              activeLocalSales: activeLocalSales,
              activeSellTxIds: activeSellTxIds,
              cloudSaleIsDeletedById: cloudSaleIsDeletedById,
              cloudActiveSellTxIds: cloudActiveSellTxIds,
              alreadyQueuedIds: queuedIds,
            );
            localRows.addAll(missingOnCloud.toPush);
            bumpUpdatedIds.addAll(missingOnCloud.bumpUpdatedIds);
          } catch (_) {}
        }

        if (localRows.isNotEmpty) {
          final pushBumpTime = DateTime.now();
          final pushBumpIso = pushBumpTime.toUtc().toIso8601String();
          const chunkSize = 150;
          for (var i = 0; i < localRows.length; i += chunkSize) {
            final chunk = localRows.sublist(i, math.min(i + chunkSize, localRows.length));
            final payload = chunk.map((s) {
              final bumped = bumpUpdatedIds.contains(s.id);
              return {
                'id': s.id,
                'user_id': userId,
                'sell_transaction_id': s.sellTransactionId,
                'lot_id': s.lotId,
                'sell_date': s.sellDate.toUtc().toIso8601String(),
                'quantity_sold': s.quantitySold,
                'sell_price_thb_satang': s.sellPriceThbSatang,
                'cost_thb_satang': s.costThbSatang,
                'realized_gain_loss_thb_satang': s.realizedGainLossThbSatang,
                'price_gain_loss_thb_satang': s.priceGainLossThbSatang,
                'fx_gain_loss_thb_satang': s.fxGainLossThbSatang,
                'sell_fx_rate': s.sellFxRate,
                'buy_fx_rate': s.buyFxRate,
                'fee_thb_satang': s.feeThbSatang,
                'created_at': s.createdAt.toUtc().toIso8601String(),
                'updated_at': bumped ? pushBumpIso : s.updatedAt.toUtc().toIso8601String(),
                'deleted_at': s.deletedAt?.toUtc().toIso8601String(),
              };
            }).toList();
            try {
              await _upsertUserScopedRows('investment_sales', payload);
              if (bumpUpdatedIds.isNotEmpty) {
                final chunkBumped = chunk.where((s) => bumpUpdatedIds.contains(s.id)).map((s) => s.id).toList();
                if (chunkBumped.isNotEmpty) {
                  await (_db.update(_db.investmentSales)..where((s) => s.id.isIn(chunkBumped))).write(
                    InvestmentSalesCompanion(updatedAt: Value(pushBumpTime)),
                  );
                }
              }
            } catch (e) {
              _recordIfMissingTable(e, 'investment_sales', missingCloudTables);
              debugPrint('[Sync] investment_sales push note: $e');
              if (pushOnly && !isMissingCloudTableError(e)) rethrow;
            }
          }
        }
      }

      if (pushOnly) return 0;

      DateTime? effectiveLastSync = fullSafePull ? null : lastSync;
      if (effectiveLastSync != null && await _hasOrphanedSellTransactions()) {
        // Force full investment_sales pull when active sell transactions are missing sale rows
        effectiveLastSync = null;
      }

      final cloudRows =
          await _fetchAllCloudRows('investment_sales', userId, updatedAfter: effectiveLastSync);

      if (cloudRows.isNotEmpty) {
        final validLotIds = (await _db.select(_db.investmentLots).get()).map((l) => l.id).toSet();
        final allLocalTxs = await (_db.selectOnly(_db.transactions)
              ..addColumns([_db.transactions.id, _db.transactions.deletedAt]))
            .get();
        final validTxIds = <String>{};
        final activeTxIds = <String>{};
        for (final row in allLocalTxs) {
          final id = row.read(_db.transactions.id);
          if (id == null) continue;
          validTxIds.add(id);
          if (row.read(_db.transactions.deletedAt) == null) {
            activeTxIds.add(id);
          }
        }

        final existingRows = await _db.select(_db.investmentSales).get();
        final existingById = {for (final r in existingRows) r.id: r};

        final cloudActiveSellTxIds = <String>{};
        for (final r in cloudRows) {
          final row = r as Map<String, dynamic>;
          if (row['deleted_at'] == null) {
            final txId = row['sell_transaction_id'] as String?;
            if (txId != null) cloudActiveSellTxIds.add(txId);
          }
        }

        await _db.batch((batch) {
          for (final r in cloudRows) {
            final row = r as Map<String, dynamic>;
            final lotId = row['lot_id'] as String;
            final sellTxId = row['sell_transaction_id'] as String;
            if (!validLotIds.contains(lotId) || !validTxIds.contains(sellTxId)) continue;

            final id = row['id'] as String;
            final cloudUpdated = DateTime.parse(row['updated_at'] as String).toLocal();
            final cloudDeletedAt =
                row['deleted_at'] != null ? DateTime.parse(row['deleted_at'] as String).toLocal() : null;
            final localRow = existingById[id];

            if (localRow != null &&
                shouldPreserveLocalActiveSaleOverCloudSoftDelete(
                  localSaleActive: localRow.deletedAt == null,
                  cloudSaleDeleted: cloudDeletedAt != null,
                  parentSellTxActive: activeTxIds.contains(sellTxId),
                  cloudHasAnotherActiveSaleForTx: cloudActiveSellTxIds.contains(sellTxId),
                )) {
              continue;
            }

            final shouldRestoreSoftDeletedLocal =
                localRow != null &&
                localRow.deletedAt != null &&
                cloudDeletedAt == null &&
                activeTxIds.contains(sellTxId);

            if (localRow != null &&
                !shouldRestoreSoftDeletedLocal &&
                !cloudUpdated.isAfter(localRow.updatedAt)) {
              continue;
            }

            pulled++;
            batch.insert(
              _db.investmentSales,
              InvestmentSalesCompanion(
                id: Value(id),
                sellTransactionId: Value(sellTxId),
                lotId: Value(lotId),
                sellDate: Value(DateTime.parse(row['sell_date'] as String).toLocal()),
                quantitySold: Value(row['quantity_sold'] as String),
                sellPriceThbSatang: Value((row['sell_price_thb_satang'] as num).toInt()),
                costThbSatang: Value((row['cost_thb_satang'] as num).toInt()),
                realizedGainLossThbSatang: Value((row['realized_gain_loss_thb_satang'] as num).toInt()),
                priceGainLossThbSatang: Value((row['price_gain_loss_thb_satang'] as num?)?.toInt() ?? 0),
                fxGainLossThbSatang: Value((row['fx_gain_loss_thb_satang'] as num?)?.toInt() ?? 0),
                sellFxRate: Value(row['sell_fx_rate'] as String? ?? '1.000000'),
                buyFxRate: Value(row['buy_fx_rate'] as String? ?? '1.000000'),
                feeThbSatang: Value((row['fee_thb_satang'] as num?)?.toInt() ?? 0),
                createdAt: Value(DateTime.parse(row['created_at'] as String).toLocal()),
                updatedAt: Value(cloudUpdated),
                deletedAt: Value(cloudDeletedAt),
              ),
              mode: InsertMode.insertOrReplace,
            );
          }
        });
      }
    } catch (e) {
      _recordIfMissingTable(e, 'investment_sales', missingCloudTables);
      debugPrint('[Sync] _syncInvestmentSales info: $e');
      if (pushOnly && !isMissingCloudTableError(e)) rethrow;
    }
    return pulled;
  }

  // ─── 13. Investment Incomes (Dividends / Interest) ─────────────────────────

  Future<int> _syncInvestmentIncomes(
    String userId,
    DateTime? lastSync, {
    bool pushOnly = false,
    bool pullOnly = false,
    bool fullSafePull = false,
    Set<String>? missingCloudTables,
  }) async {
    int pulled = 0;
    try {
      if (!pullOnly) {
        final q = _db.select(_db.investmentIncomes);
        if (lastSync != null) q.where((t) => t.updatedAt.isBiggerThanValue(lastSync));
        final localRows = await q.get();

        if (localRows.isNotEmpty) {
          const chunkSize = 150;
          for (var i = 0; i < localRows.length; i += chunkSize) {
            final chunk = localRows.sublist(i, math.min(i + chunkSize, localRows.length));
            final payload = chunk.map((inc) => {
              'id': inc.id,
              'user_id': userId,
              'transaction_id': inc.transactionId,
              'asset_id': inc.assetId,
              'income_type': inc.incomeType,
              'gross_amount_original_satang': inc.grossAmountOriginalSatang,
              'currency_code': inc.currencyCode,
              'fx_rate': inc.fxRate,
              'gross_amount_thb_satang': inc.grossAmountThbSatang,
              'withholding_tax_thb_satang': inc.withholdingTaxThbSatang,
              'dividend_tax_credit_satang': inc.dividendTaxCreditSatang,
              'net_amount_thb_satang': inc.netAmountThbSatang,
              'is_foreign_income': inc.isForeignIncome,
              'note': inc.note,
              'created_at': inc.createdAt.toUtc().toIso8601String(),
              'updated_at': inc.updatedAt.toUtc().toIso8601String(),
              'deleted_at': inc.deletedAt?.toUtc().toIso8601String(),
            }).toList();
            try {
              await _upsertUserScopedRows('investment_incomes', payload);
            } catch (e) {
              _recordIfMissingTable(e, 'investment_incomes', missingCloudTables);
              debugPrint('[Sync] investment_incomes push note: $e');
              if (pushOnly && !isMissingCloudTableError(e)) rethrow;
            }
          }
        }
      }

      if (pushOnly) return 0;

      final pullLastSync = fullSafePull ? null : lastSync;
      final cloudRows =
          await _fetchAllCloudRows('investment_incomes', userId, updatedAfter: pullLastSync);

      if (cloudRows.isNotEmpty) {
        final validAssetIds = (await _db.select(_db.assets).get()).map((a) => a.id).toSet();
        final validTxIds = (await (_db.selectOnly(_db.transactions)..addColumns([_db.transactions.id])).get())
            .map((r) => r.read(_db.transactions.id)!)
            .toSet();
        final validCurrencies = (await _db.select(_db.currencies).get()).map((c) => c.code).toSet();
        final existingRows = await _db.select(_db.investmentIncomes).get();
        final existingUpdated = {for (final r in existingRows) r.id: r.updatedAt};

        await _db.batch((batch) {
          for (final r in cloudRows) {
            final row = r as Map<String, dynamic>;
            final assetId = row['asset_id'] as String;
            final txId = row['transaction_id'] as String;
            final currencyCode = row['currency_code'] as String? ?? 'THB';
            if (!validAssetIds.contains(assetId) || !validTxIds.contains(txId) || !validCurrencies.contains(currencyCode)) {
              continue;
            }

            final id = row['id'] as String;
            final cloudUpdated = DateTime.parse(row['updated_at'] as String).toLocal();
            final localUpdated = existingUpdated[id];
            if (localUpdated != null && !cloudUpdated.isAfter(localUpdated)) continue;

            pulled++;
            batch.insert(
              _db.investmentIncomes,
              InvestmentIncomesCompanion(
                id: Value(id),
                transactionId: Value(txId),
                assetId: Value(assetId),
                incomeType: Value(row['income_type'] as String),
                grossAmountOriginalSatang: Value((row['gross_amount_original_satang'] as num).toInt()),
                currencyCode: Value(currencyCode),
                fxRate: Value(row['fx_rate'] as String? ?? '1.000000'),
                grossAmountThbSatang: Value((row['gross_amount_thb_satang'] as num).toInt()),
                withholdingTaxThbSatang: Value((row['withholding_tax_thb_satang'] as num?)?.toInt() ?? 0),
                dividendTaxCreditSatang: Value((row['dividend_tax_credit_satang'] as num?)?.toInt() ?? 0),
                netAmountThbSatang: Value((row['net_amount_thb_satang'] as num).toInt()),
                isForeignIncome: Value(row['is_foreign_income'] as bool? ?? false),
                note: Value(row['note'] as String?),
                createdAt: Value(DateTime.parse(row['created_at'] as String).toLocal()),
                updatedAt: Value(cloudUpdated),
                deletedAt: Value(row['deleted_at'] != null ? DateTime.parse(row['deleted_at'] as String).toLocal() : null),
              ),
              mode: InsertMode.insertOrReplace,
            );
          }
        });
      }
    } catch (e) {
      _recordIfMissingTable(e, 'investment_incomes', missingCloudTables);
      debugPrint('[Sync] _syncInvestmentIncomes info: $e');
      if (pushOnly && !isMissingCloudTableError(e)) rethrow;
    }
    return pulled;
  }

  // ─── 14. Tax Deductions ─────────────────────────────────────────────────────

  Future<int> _syncTaxDeductions(
    String userId,
    DateTime? lastSync, {
    bool pushOnly = false,
    bool pullOnly = false,
    bool fullSafePull = false,
    Set<String>? missingCloudTables,
  }) async {
    int pulled = 0;
    try {
      if (!pullOnly) {
        final q = _db.select(_db.taxDeductions);
        if (lastSync != null) q.where((t) => t.updatedAt.isBiggerThanValue(lastSync));
        final localRows = await q.get();

        if (localRows.isNotEmpty) {
          const chunkSize = 150;
          for (var i = 0; i < localRows.length; i += chunkSize) {
            final chunk = localRows.sublist(i, math.min(i + chunkSize, localRows.length));
            final payload = chunk.map((d) => {
              'id': d.id,
              'user_id': userId,
              'tax_year': d.taxYear,
              'deduction_group': d.deductionGroup,
              'deduction_type': d.deductionType,
              'amount_satang': d.amountSatang,
              'transaction_id': d.transactionId,
              'note': d.note,
              'created_at': d.createdAt.toUtc().toIso8601String(),
              'updated_at': d.updatedAt.toUtc().toIso8601String(),
              'deleted_at': d.deletedAt?.toUtc().toIso8601String(),
            }).toList();
            try {
              await _upsertUserScopedRows('tax_deductions', payload);
            } catch (e) {
              _recordIfMissingTable(e, 'tax_deductions', missingCloudTables);
              debugPrint('[Sync] tax_deductions push note: $e');
              if (pushOnly && !isMissingCloudTableError(e)) rethrow;
            }
          }
        }
      }

      if (pushOnly) return 0;

      final pullLastSync = fullSafePull ? null : lastSync;
      final cloudRows =
          await _fetchAllCloudRows('tax_deductions', userId, updatedAfter: pullLastSync);

      if (cloudRows.isNotEmpty) {
        final validTxIds = (await (_db.selectOnly(_db.transactions)..addColumns([_db.transactions.id])).get())
            .map((r) => r.read(_db.transactions.id)!)
            .toSet();
        final existingRows = await _db.select(_db.taxDeductions).get();
        final existingUpdated = {for (final r in existingRows) r.id: r.updatedAt};

        await _db.batch((batch) {
          for (final r in cloudRows) {
            final row = r as Map<String, dynamic>;
            final rawTxId = row['transaction_id'] as String?;
            final safeTxId = (rawTxId != null && validTxIds.contains(rawTxId)) ? rawTxId : null;

            final id = row['id'] as String;
            final cloudUpdated = DateTime.parse(row['updated_at'] as String).toLocal();
            final localUpdated = existingUpdated[id];
            if (localUpdated != null && !cloudUpdated.isAfter(localUpdated)) continue;

            pulled++;
            batch.insert(
              _db.taxDeductions,
              TaxDeductionsCompanion(
                id: Value(id),
                taxYear: Value((row['tax_year'] as num).toInt()),
                deductionGroup: Value(row['deduction_group'] as String),
                deductionType: Value(row['deduction_type'] as String),
                amountSatang: Value((row['amount_satang'] as num).toInt()),
                transactionId: Value(safeTxId),
                note: Value(row['note'] as String?),
                createdAt: Value(DateTime.parse(row['created_at'] as String).toLocal()),
                updatedAt: Value(cloudUpdated),
                deletedAt: Value(row['deleted_at'] != null ? DateTime.parse(row['deleted_at'] as String).toLocal() : null),
              ),
              mode: InsertMode.insertOrReplace,
            );
          }
        });
      }
    } catch (e) {
      _recordIfMissingTable(e, 'tax_deductions', missingCloudTables);
      debugPrint('[Sync] _syncTaxDeductions info: $e');
      if (pushOnly && !isMissingCloudTableError(e)) rethrow;
    }
    return pulled;
  }

  // ─── 15. Foreign Remittances ────────────────────────────────────────────────

  Future<int> _syncForeignRemittances(
    String userId,
    DateTime? lastSync, {
    bool pushOnly = false,
    bool pullOnly = false,
    bool fullSafePull = false,
    Set<String>? missingCloudTables,
  }) async {
    int pulled = 0;
    try {
      if (!pullOnly) {
        final q = _db.select(_db.foreignRemittances);
        if (lastSync != null) q.where((t) => t.updatedAt.isBiggerThanValue(lastSync));
        final localRows = await q.get();

        if (localRows.isNotEmpty) {
          const chunkSize = 150;
          for (var i = 0; i < localRows.length; i += chunkSize) {
            final chunk = localRows.sublist(i, math.min(i + chunkSize, localRows.length));
            final payload = chunk.map((f) => {
              'id': f.id,
              'user_id': userId,
              'remittance_transaction_id': f.remittanceTransactionId,
              'source_account_id': f.sourceAccountId,
              'destination_account_id': f.destinationAccountId,
              'tax_year_earned': f.taxYearEarned,
              'tax_year_remitted': f.taxYearRemitted,
              'remittance_date': f.remittanceDate.toUtc().toIso8601String(),
              'income_source_type': f.incomeSourceType,
              'is_principal': f.isPrincipal,
              'amount_original_satang': f.amountOriginalSatang,
              'currency_code': f.currencyCode,
              'fx_rate': f.fxRate,
              'amount_thb_satang': f.amountThbSatang,
              'is_taxable': f.isTaxable,
              'taxable_reason': f.taxableReason,
              'note': f.note,
              'created_at': f.createdAt.toUtc().toIso8601String(),
              'updated_at': f.updatedAt.toUtc().toIso8601String(),
              'deleted_at': f.deletedAt?.toUtc().toIso8601String(),
            }).toList();
            try {
              await _upsertUserScopedRows('foreign_remittances', payload);
            } catch (e) {
              _recordIfMissingTable(e, 'foreign_remittances', missingCloudTables);
              debugPrint('[Sync] foreign_remittances push note: $e');
              if (pushOnly && !isMissingCloudTableError(e)) rethrow;
            }
          }
        }
      }

      if (pushOnly) return 0;

      final pullLastSync = fullSafePull ? null : lastSync;
      final cloudRows =
          await _fetchAllCloudRows('foreign_remittances', userId, updatedAfter: pullLastSync);

      if (cloudRows.isNotEmpty) {
        final validAccountIds = (await _db.select(_db.accounts).get()).map((a) => a.id).toSet();
        final validTxIds = (await (_db.selectOnly(_db.transactions)..addColumns([_db.transactions.id])).get())
            .map((r) => r.read(_db.transactions.id)!)
            .toSet();
        final validCurrencies = (await _db.select(_db.currencies).get()).map((c) => c.code).toSet();
        final existingRows = await _db.select(_db.foreignRemittances).get();
        final existingUpdated = {for (final r in existingRows) r.id: r.updatedAt};

        await _db.batch((batch) {
          for (final r in cloudRows) {
            final row = r as Map<String, dynamic>;
            final remitTxId = row['remittance_transaction_id'] as String;
            final srcAccId = row['source_account_id'] as String;
            final dstAccId = row['destination_account_id'] as String?;
            final currencyCode = row['currency_code'] as String? ?? 'USD';
            if (!validTxIds.contains(remitTxId) ||
                !validAccountIds.contains(srcAccId) ||
                !validCurrencies.contains(currencyCode)) {
              continue;
            }
            if (dstAccId != null && !validAccountIds.contains(dstAccId)) continue;

            final id = row['id'] as String;
            final cloudUpdated = DateTime.parse(row['updated_at'] as String).toLocal();
            final localUpdated = existingUpdated[id];
            if (localUpdated != null && !cloudUpdated.isAfter(localUpdated)) continue;

            pulled++;
            batch.insert(
              _db.foreignRemittances,
              ForeignRemittancesCompanion(
                id: Value(id),
                remittanceTransactionId: Value(remitTxId),
                sourceAccountId: Value(srcAccId),
                destinationAccountId: Value(dstAccId),
                taxYearEarned: Value((row['tax_year_earned'] as num?)?.toInt()),
                taxYearRemitted: Value((row['tax_year_remitted'] as num?)?.toInt()),
                remittanceDate: Value(DateTime.parse(row['remittance_date'] as String).toLocal()),
                incomeSourceType: Value(row['income_source_type'] as String? ?? 'capital_gain'),
                isPrincipal: Value(row['is_principal'] as bool? ?? false),
                amountOriginalSatang: Value((row['amount_original_satang'] as num).toInt()),
                currencyCode: Value(currencyCode),
                fxRate: Value(row['fx_rate'] as String? ?? '1.000000'),
                amountThbSatang: Value((row['amount_thb_satang'] as num).toInt()),
                isTaxable: Value(row['is_taxable'] as bool? ?? true),
                taxableReason: Value(row['taxable_reason'] as String?),
                note: Value(row['note'] as String?),
                createdAt: Value(DateTime.parse(row['created_at'] as String).toLocal()),
                updatedAt: Value(cloudUpdated),
                deletedAt: Value(row['deleted_at'] != null ? DateTime.parse(row['deleted_at'] as String).toLocal() : null),
              ),
              mode: InsertMode.insertOrReplace,
            );
          }
        });
      }
    } catch (e) {
      _recordIfMissingTable(e, 'foreign_remittances', missingCloudTables);
      debugPrint('[Sync] _syncForeignRemittances info: $e');
      if (pushOnly && !isMissingCloudTableError(e)) rethrow;
    }
    return pulled;
  }

  // ─── 16. Tax Residency Records ──────────────────────────────────────────────

  Future<int> _syncTaxResidencyRecords(
    String userId,
    DateTime? lastSync, {
    bool pushOnly = false,
    bool pullOnly = false,
    bool fullSafePull = false,
    Set<String>? missingCloudTables,
  }) async {
    int pulled = 0;
    try {
      if (!pullOnly) {
        final q = _db.select(_db.taxResidencyRecords);
        if (lastSync != null) q.where((t) => t.updatedAt.isBiggerThanValue(lastSync));
        final localRows = await q.get();

        if (localRows.isNotEmpty) {
          final payload = localRows.map((r) => {
            'id': r.id,
            'user_id': userId,
            'tax_year': r.taxYear,
            'days_in_thailand': r.daysInThailand,
            'note': r.note,
            'sync_version': r.syncVersion,
            'created_at': r.createdAt.toUtc().toIso8601String(),
            'updated_at': r.updatedAt.toUtc().toIso8601String(),
            'deleted_at': r.deletedAt?.toUtc().toIso8601String(),
          }).toList();
          try {
            await _upsertUserScopedRows('tax_residency_records', payload);
          } catch (e) {
            _recordIfMissingTable(e, 'tax_residency_records', missingCloudTables);
            debugPrint('[Sync] tax_residency_records push note: $e');
            if (pushOnly && !isMissingCloudTableError(e)) rethrow;
          }
        }
      }

      if (pushOnly) return 0;

      final pullLastSync = fullSafePull ? null : lastSync;
      final cloudRows =
          await _fetchAllCloudRows('tax_residency_records', userId, updatedAfter: pullLastSync);

      if (cloudRows.isNotEmpty) {
        final existingRows = await _db.select(_db.taxResidencyRecords).get();
        final existingUpdated = {for (final r in existingRows) r.id: r.updatedAt};

        await _db.batch((batch) {
          for (final r in cloudRows) {
            final row = r as Map<String, dynamic>;
            final id = row['id'] as String;
            final cloudUpdated = DateTime.parse(row['updated_at'] as String).toLocal();
            final localUpdated = existingUpdated[id];
            if (localUpdated != null && !cloudUpdated.isAfter(localUpdated)) continue;

            pulled++;
            batch.insert(
              _db.taxResidencyRecords,
              TaxResidencyRecordsCompanion(
                id: Value(id),
                taxYear: Value((row['tax_year'] as num).toInt()),
                daysInThailand: Value((row['days_in_thailand'] as num?)?.toInt() ?? 0),
                note: Value(row['note'] as String?),
                syncVersion: Value((row['sync_version'] as num?)?.toInt() ?? 1),
                createdAt: Value(DateTime.parse(row['created_at'] as String).toLocal()),
                updatedAt: Value(cloudUpdated),
                deletedAt: Value(row['deleted_at'] != null ? DateTime.parse(row['deleted_at'] as String).toLocal() : null),
              ),
              mode: InsertMode.insertOrReplace,
            );
          }
        });
      }
    } catch (e) {
      _recordIfMissingTable(e, 'tax_residency_records', missingCloudTables);
      debugPrint('[Sync] _syncTaxResidencyRecords info: $e');
      if (pushOnly && !isMissingCloudTableError(e)) rethrow;
    }
    return pulled;
  }

  // ─── 17. Financial Health Settings ──────────────────────────────────────────

  Future<int> _syncFinancialHealthSettings(
    String userId,
    DateTime? lastSync, {
    bool pushOnly = false,
    bool pullOnly = false,
    bool fullSafePull = false,
    Set<String>? missingCloudTables,
  }) async {
    int pulled = 0;
    try {
      List<dynamic> cloudRows = const [];
      Map<String, DateTime> cloudUpdatedByMetric = {};
      final shouldPullBeforePush = !pushOnly && !pullOnly;

      if (!pushOnly) {
        final pullLastSync = (fullSafePull || shouldPullBeforePush) ? null : lastSync;
        cloudRows = await _fetchAllCloudRows(
          'financial_health_settings',
          userId,
          updatedAfter: pullLastSync,
        );
        cloudUpdatedByMetric = {
          for (final r in cloudRows)
            if ((r as Map<String, dynamic>)['metric_code'] is String && r['updated_at'] is String)
              r['metric_code'] as String: DateTime.parse(r['updated_at'] as String).toUtc(),
        };
      }

      if (!pullOnly) {
        final q = _db.select(_db.financialHealthSettings);
        if (lastSync != null) q.where((t) => t.updatedAt.isBiggerThanValue(lastSync));
        final candidateRows = await q.get();
        final localRows = shouldPullBeforePush
            ? candidateRows
                .where((s) => shouldPushRowOverCloud(
                      localUpdatedAt: s.updatedAt,
                      cloudUpdatedAt: cloudUpdatedByMetric[s.metricCode],
                      seedEpoch: SeedData.seedEpoch,
                    ))
                .toList()
            : candidateRows;

        if (localRows.isNotEmpty) {
          final payload = localRows.map((s) => {
            'id': s.id,
            'user_id': userId,
            'metric_code': s.metricCode,
            'target_operator': s.targetOperator,
            'target_value': s.targetValue,
            'warning_value': s.warningValue,
            'user_param1_satang': s.userParam1Satang,
            'user_param2_satang': s.userParam2Satang,
            'created_at': s.createdAt.toUtc().toIso8601String(),
            'updated_at': s.updatedAt.toUtc().toIso8601String(),
            'deleted_at': s.deletedAt?.toUtc().toIso8601String(),
          }).toList();
          try {
            await _supabase.from('financial_health_settings').upsert(payload, onConflict: 'user_id,metric_code');
          } catch (_) {
            try {
              await _upsertUserScopedRows('financial_health_settings', payload);
            } catch (e) {
              _recordIfMissingTable(e, 'financial_health_settings', missingCloudTables);
              debugPrint('[Sync] financial_health_settings push note: $e');
              if (pushOnly && !isMissingCloudTableError(e)) rethrow;
            }
          }
        }
      }

      if (pushOnly) return 0;

      if (cloudRows.isNotEmpty) {
        final existingRows = await _db.select(_db.financialHealthSettings).get();
        final byMetric = {for (final r in existingRows) r.metricCode: r};
        final seedCutoffUtc = SeedData.seedEpoch.toUtc().add(const Duration(seconds: 5));

        for (final r in cloudRows) {
          final row = r as Map<String, dynamic>;
          final id = row['id'] as String;
          final metricCode = row['metric_code'] as String;
          final cloudUpdated = DateTime.parse(row['updated_at'] as String).toLocal();
          final existing = byMetric[metricCode];
          final existingIsSeed = existing != null && !existing.updatedAt.toUtc().isAfter(seedCutoffUtc);
          if (existing != null && !existingIsSeed && !cloudUpdated.isAfter(existing.updatedAt)) continue;

          if (existing != null && existing.id != id) {
            // Avoid UNIQUE constraint failure on metric_code when devices generated different UUIDs
            await (_db.delete(_db.financialHealthSettings)..where((t) => t.id.equals(existing.id))).go();
          }

          pulled++;
          await _db.into(_db.financialHealthSettings).insertOnConflictUpdate(
            FinancialHealthSettingsCompanion(
              id: Value(id),
              metricCode: Value(metricCode),
              targetOperator: Value(row['target_operator'] as String),
              targetValue: Value(row['target_value'] as String),
              warningValue: Value(row['warning_value'] as String?),
              userParam1Satang: Value((row['user_param1_satang'] as num?)?.toInt()),
              userParam2Satang: Value((row['user_param2_satang'] as num?)?.toInt()),
              createdAt: Value(DateTime.parse(row['created_at'] as String).toLocal()),
              updatedAt: Value(cloudUpdated),
              deletedAt: Value(row['deleted_at'] != null ? DateTime.parse(row['deleted_at'] as String).toLocal() : null),
            ),
          );
        }
      }
    } catch (e) {
      _recordIfMissingTable(e, 'financial_health_settings', missingCloudTables);
      debugPrint('[Sync] _syncFinancialHealthSettings info: $e');
      if (pushOnly && !isMissingCloudTableError(e)) rethrow;
    }
    return pulled;
  }

  // ─── 18. Balance Snapshots ──────────────────────────────────────────────────

  Future<int> _syncBalanceSnapshots(
    String userId,
    DateTime? lastSync, {
    bool pushOnly = false,
    bool pullOnly = false,
    bool fullSafePull = false,
    Set<String>? missingCloudTables,
  }) async {
    int pulled = 0;
    try {
      if (!pullOnly) {
        final q = _db.select(_db.balanceSnapshots);
        if (lastSync != null) q.where((t) => t.updatedAt.isBiggerThanValue(lastSync));
        final localRows = await q.get();

        if (localRows.isNotEmpty) {
          const chunkSize = 150;
          for (var i = 0; i < localRows.length; i += chunkSize) {
            final chunk = localRows.sublist(i, math.min(i + chunkSize, localRows.length));
            final payload = chunk.map((b) => {
              'id': b.id,
              'user_id': userId,
              'account_id': b.accountId,
              'snapshot_date': b.snapshotDate.toUtc().toIso8601String(),
              'closing_balance_satang': b.closingBalanceSatang,
              'currency_code': b.currencyCode,
              'created_at': b.createdAt.toUtc().toIso8601String(),
              'updated_at': b.updatedAt.toUtc().toIso8601String(),
            }).toList();
            try {
              await _upsertUserScopedRows('balance_snapshots', payload);
            } catch (e) {
              _recordIfMissingTable(e, 'balance_snapshots', missingCloudTables);
              debugPrint('[Sync] balance_snapshots push note: $e');
              if (pushOnly && !isMissingCloudTableError(e)) rethrow;
            }
          }
        }
      }

      if (pushOnly) return 0;

      final pullLastSync = fullSafePull ? null : lastSync;
      final cloudRows =
          await _fetchAllCloudRows('balance_snapshots', userId, updatedAfter: pullLastSync);

      if (cloudRows.isNotEmpty) {
        final validAccountIds = (await _db.select(_db.accounts).get()).map((a) => a.id).toSet();
        final validCurrencies = (await _db.select(_db.currencies).get()).map((c) => c.code).toSet();
        final existingRows = await _db.select(_db.balanceSnapshots).get();
        final existingUpdated = {for (final r in existingRows) r.id: r.updatedAt};

        await _db.batch((batch) {
          for (final r in cloudRows) {
            final row = r as Map<String, dynamic>;
            final accountId = row['account_id'] as String;
            final currencyCode = row['currency_code'] as String? ?? 'THB';
            if (!validAccountIds.contains(accountId) || !validCurrencies.contains(currencyCode)) continue;

            final id = row['id'] as String;
            final cloudUpdated = DateTime.parse(row['updated_at'] as String).toLocal();
            final localUpdated = existingUpdated[id];
            if (localUpdated != null && !cloudUpdated.isAfter(localUpdated)) continue;

            pulled++;
            batch.insert(
              _db.balanceSnapshots,
              BalanceSnapshotsCompanion(
                id: Value(id),
                accountId: Value(accountId),
                snapshotDate: Value(DateTime.parse(row['snapshot_date'] as String).toLocal()),
                closingBalanceSatang: Value((row['closing_balance_satang'] as num).toInt()),
                currencyCode: Value(currencyCode),
                createdAt: Value(DateTime.parse(row['created_at'] as String).toLocal()),
                updatedAt: Value(cloudUpdated),
              ),
              mode: InsertMode.insertOrReplace,
            );
          }
        });
      }
    } catch (e) {
      _recordIfMissingTable(e, 'balance_snapshots', missingCloudTables);
      debugPrint('[Sync] _syncBalanceSnapshots info: $e');
      if (pushOnly && !isMissingCloudTableError(e)) rethrow;
    }
    return pulled;
  }

  @override
  void dispose() {
    _connectivitySub?.cancel();
    _authSub?.cancel();
    _dbUpdatesSub?.cancel();
    _autoSyncDebounceTimer?.cancel();
    super.dispose();
  }
}

// ─── Provider ─────────────────────────────────────────────────────────────────

final syncServiceProvider = StateNotifierProvider<SyncService, SyncState>((ref) {
  final supabase = ref.watch(supabaseClientProvider);
  final db = ref.watch(databaseProvider);
  final auth = ref.watch(authServiceProvider);
  final service = SyncService(supabase, db, auth);
  service.onSyncCompleted = () {
    try {
      ref.read(transactionsVersionProvider.notifier).state++;
    } catch (_) {}
  };
  return service;
});
