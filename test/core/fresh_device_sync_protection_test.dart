import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/seed_data.dart';
import 'package:myfinance/core/services/sqlite_reader/sqlite_reader.dart';
import 'package:myfinance/core/sync/cloud_vault_snapshot_helper.dart';
import 'package:myfinance/core/sync/sync_service.dart';

void main() {
  group('Fresh-Device Sync Protection & Fix Cost Preservation', () {
    test('SeedData inserts defaults using fixed seedEpoch (year 2000)', () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      await SeedData.insertSeedData(db);
      await SeedData.insertTaxRulesSeedData(db);

      final cats = await db.select(db.categories).get();
      final accs = await db.select(db.accounts).get();
      final health = await db.select(db.financialHealthSettings).get();
      final rules = await db.select(db.taxRules).get();

      expect(cats, isNotEmpty);
      expect(accs, isNotEmpty);
      expect(health, isNotEmpty);
      expect(rules, isNotEmpty);

      for (final c in cats) {
        expect(c.updatedAt.toUtc(), equals(SeedData.seedEpoch));
      }
      for (final a in accs) {
        expect(a.updatedAt.toUtc(), equals(SeedData.seedEpoch));
      }
      for (final h in health) {
        expect(h.updatedAt.toUtc(), equals(SeedData.seedEpoch));
      }
      for (final r in rules) {
        expect(r.updatedAt.toUtc(), equals(SeedData.seedEpoch));
      }

      await db.close();
    });

    test('shouldPushRowOverCloud blocks untouched seed rows and stale rows over cloud', () {
      final cloudTime = DateTime.utc(2026, 10, 1, 12, 0);
      final olderLocal = DateTime.utc(2026, 9, 1, 12, 0);
      final newerLocal = DateTime.utc(2026, 11, 1, 12, 0);

      // Missing on cloud -> safe to push
      expect(
        SyncService.shouldPushRowOverCloud(
          localUpdatedAt: SeedData.seedEpoch,
          cloudUpdatedAt: null,
          seedEpoch: SeedData.seedEpoch,
        ),
        isTrue,
      );

      // Seed row vs existing cloud row -> NEVER overwrite cloud
      expect(
        SyncService.shouldPushRowOverCloud(
          localUpdatedAt: SeedData.seedEpoch,
          cloudUpdatedAt: DateTime.utc(1999, 1, 1),
          seedEpoch: SeedData.seedEpoch,
        ),
        isFalse,
      );
      expect(
        SyncService.shouldPushRowOverCloud(
          localUpdatedAt: SeedData.seedEpoch.add(const Duration(seconds: 2)),
          cloudUpdatedAt: cloudTime,
          seedEpoch: SeedData.seedEpoch,
        ),
        isFalse,
      );

      // Older local user edit vs newer cloud -> do NOT overwrite cloud
      expect(
        SyncService.shouldPushRowOverCloud(
          localUpdatedAt: olderLocal,
          cloudUpdatedAt: cloudTime,
          seedEpoch: SeedData.seedEpoch,
        ),
        isFalse,
      );

      // Newer local user edit vs older cloud -> push!
      expect(
        SyncService.shouldPushRowOverCloud(
          localUpdatedAt: newerLocal,
          cloudUpdatedAt: cloudTime,
          seedEpoch: SeedData.seedEpoch,
        ),
        isTrue,
      );
    });

    test('isDatabaseVirginSeedOnly detects untouched seed DB vs modified DB', () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      await SeedData.insertSeedData(db);

      expect(await SyncService.isDatabaseVirginSeedOnly(db), isTrue);

      // Enabling Fix Cost on a category marks DB as user-modified
      await db.categoriesDao.setExcludeFromBudget('cat-exp-0000-4000-8000-000000000002', true);
      expect(await SyncService.isDatabaseVirginSeedOnly(db), isFalse);

      await db.close();
    });

    test('isDatabaseVirginSeedOnly returns false when a transaction exists', () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      await SeedData.insertSeedData(db);
      final now = DateTime.now();

      await db.into(db.transactions).insert(
            TransactionsCompanion.insert(
              id: 'tx-1',
              transactionType: 'expense',
              sourceAccountId: const Value('00000000-0000-4000-8000-000000000001'),
              amountOriginalSatang: 10000,
              currencyCode: 'THB',
              amountThbSatang: 10000,
              transactionDate: now,
              createdAt: now,
              updatedAt: now,
            ),
          );

      expect(await SyncService.isDatabaseVirginSeedOnly(db), isFalse);

      await db.close();
    });

    test('CloudVaultSnapshotHelper restores exclude_from_budget and sort_order', () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      await SeedData.insertSeedData(db);

      // Ensure Housing starts as NOT excluded and sortOrder = 0
      final before = await db.categoriesDao.getCategoryById('cat-exp-0000-4000-8000-000000000002');
      expect(before?.excludeFromBudget, isFalse);
      expect(before?.sortOrder, equals(0));

      final backupData = SqliteBackupData(
        accountsCount: 0,
        transactionsCount: 0,
        allTables: {
          'categories': [
            {
              'id': 'cat-exp-0000-4000-8000-000000000002',
              'exclude_from_budget': 1,
              'sort_order': 3,
            },
          ],
        },
      );

      final repaired = await CloudVaultSnapshotHelper.mergeMissingMetadataFromBackupData(backupData, db);
      expect(repaired, equals(1));

      final after = await db.categoriesDao.getCategoryById('cat-exp-0000-4000-8000-000000000002');
      expect(after?.excludeFromBudget, isTrue);
      expect(after?.sortOrder, equals(3));

      await db.close();
    });
  });
}
