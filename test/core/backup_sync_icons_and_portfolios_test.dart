import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';
import 'package:myfinance/core/services/backup_restore_service.dart';
import 'package:myfinance/core/services/sqlite_reader/sqlite_reader.dart';
import 'package:myfinance/core/sync/cloud_vault_snapshot_helper.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  Future<AppDatabase> seedRichDb() async {
    final db = AppDatabase.forTesting(inMemoryConnection());
    final now = DateTime(2026, 12, 11, 10, 0);

    await db.into(db.accounts).insert(
          AccountsCompanion.insert(
            id: 'acc-custom-img',
            name: 'SCB Private',
            accountType: 'bank',
            currencyCode: 'THB',
            isDomestic: true,
            isDefault: const Value(true),
            icon: const Value('data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=='),
            createdAt: now,
            updatedAt: now,
          ),
        );

    await db.into(db.categories).insert(
          CategoriesCompanion.insert(
            id: 'cat-coffee-custom',
            nameTh: 'กาแฟพิเศษ',
            nameEn: 'Specialty Coffee',
            categoryType: 'expense',
            icon: const Value('local_cafe'),
            color: const Value('#FF5C9D'),
            excludeFromBudget: const Value(true),
            createdAt: now,
            updatedAt: now,
          ),
        );

    await db.into(db.investmentPortfolios).insert(
          InvestmentPortfoliosCompanion.insert(
            id: 'port-longterm',
            name: 'พอร์ตเกษียณระยะยาว',
            description: const Value('US ETF + Thai Equity'),
            color: const Value('#2563EB'),
            createdAt: now,
            updatedAt: now,
          ),
        );

    await db.into(db.assets).insert(
          AssetsCompanion.insert(
            id: 'asset-nvda',
            symbol: 'NVDA',
            name: 'NVIDIA Corp',
            assetType: 'us_stock',
            currencyCode: 'USD',
            defaultAccountId: 'acc-custom-img',
            icon: const Value('trending_up'),
            portfolioId: const Value('port-longterm'),
            createdAt: now,
            updatedAt: now,
          ),
        );

    return db;
  }

  group('Backup & Sync Integrity — Account/Category Icons & Investment Portfolios', () {
    test('CloudVaultSnapshotHelper pack & unpack preserves base64 icons and asset portfolios',
        () async {
      final srcDb = await seedRichDb();
      addTearDown(() => srcDb.close());
      final dstDb = AppDatabase.forTesting(inMemoryConnection());
      addTearDown(() => dstDb.close());

      final packed = await CloudVaultSnapshotHelper.packDatabaseToCompressedBase64(srcDb);
      expect(packed.base64Payload, isNotEmpty);

      final ok = await CloudVaultSnapshotHelper.unpackCompressedBase64ToDatabase(
        packed.base64Payload,
        dstDb,
      );
      expect(ok, isTrue);

      final acc = await (dstDb.select(dstDb.accounts)
            ..where((a) => a.id.equals('acc-custom-img')))
          .getSingle();
      expect(acc.icon, startsWith('data:image/png;base64,'));
      expect(acc.isDefault, isTrue);

      final cat = await (dstDb.select(dstDb.categories)
            ..where((c) => c.id.equals('cat-coffee-custom')))
          .getSingle();
      expect(cat.icon, 'local_cafe');
      expect(cat.color, '#FF5C9D');
      expect(cat.excludeFromBudget, isTrue);

      final portfolios = await dstDb.select(dstDb.investmentPortfolios).get();
      expect(portfolios.map((p) => p.id), contains('port-longterm'));
      expect(portfolios.first.name, 'พอร์ตเกษียณระยะยาว');

      final asset = await (dstDb.select(dstDb.assets)
            ..where((a) => a.id.equals('asset-nvda')))
          .getSingle();
      expect(asset.portfolioId, 'port-longterm');
      expect(asset.icon, 'trending_up');
    });

    test('BackupRestoreService & SqliteBackupData preserve investment_portfolios and icons',
        () async {
      final srcDb = await seedRichDb();
      addTearDown(() => srcDb.close());
      final dstDb = AppDatabase.forTesting(inMemoryConnection());
      addTearDown(() => dstDb.close());

      final rawSqlite = await dumpDriftDatabaseToSqliteBytes(srcDb);
      final parsed = await readSqliteBackupData(rawSqlite);

      expect(parsed.investmentPortfolios, hasLength(1));
      expect(parsed.investmentPortfolios.first['id'], 'port-longterm');

      final service = BackupRestoreService(db: dstDb);
      final restoredOk = await service.restoreDatabase(bytes: rawSqlite);
      expect(restoredOk, isTrue);

      final portfolios = await dstDb.select(dstDb.investmentPortfolios).get();
      expect(portfolios, hasLength(1));
      expect(portfolios.first.name, 'พอร์ตเกษียณระยะยาว');

      final asset = await (dstDb.select(dstDb.assets)
            ..where((a) => a.id.equals('asset-nvda')))
          .getSingle();
      expect(asset.portfolioId, 'port-longterm');
    });

    test('mergeMissingMetadataFromBackupData heals null icons and portfolio_id without clobbering existing data',
        () async {
      final srcDb = await seedRichDb();
      addTearDown(() => srcDb.close());
      final rawSqlite = await dumpDriftDatabaseToSqliteBytes(srcDb);
      final snapshotData = await readSqliteBackupData(rawSqlite);

      // Simulate a cloud pull where Supabase lacked accounts.icon, categories.icon,
      // investment_portfolios table, and assets.portfolio_id
      final pulledDb = AppDatabase.forTesting(inMemoryConnection());
      addTearDown(() => pulledDb.close());
      final now = DateTime(2026, 12, 11, 11, 0);

      await pulledDb.into(pulledDb.accounts).insert(
            AccountsCompanion.insert(
              id: 'acc-custom-img',
              name: 'SCB Private Updated Name',
              accountType: 'bank',
              currencyCode: 'THB',
              isDomestic: true,
              icon: const Value(null), // stripped by cloud
              createdAt: now,
              updatedAt: now,
            ),
          );
      await pulledDb.into(pulledDb.categories).insert(
            CategoriesCompanion.insert(
              id: 'cat-coffee-custom',
              nameTh: 'กาแฟพิเศษ',
              nameEn: 'Specialty Coffee',
              categoryType: 'expense',
              icon: const Value(null), // stripped by cloud
              color: const Value('#112233'), // keep non-null value
              createdAt: now,
              updatedAt: now,
            ),
          );
      await pulledDb.into(pulledDb.assets).insert(
            AssetsCompanion.insert(
              id: 'asset-nvda',
              symbol: 'NVDA',
              name: 'NVIDIA Corp',
              assetType: 'us_stock',
              currencyCode: 'USD',
              defaultAccountId: 'acc-custom-img',
              icon: const Value(null), // stripped by cloud
              portfolioId: const Value(null), // stripped by cloud
              createdAt: now,
              updatedAt: now,
            ),
          );

      final repaired = await CloudVaultSnapshotHelper.mergeMissingMetadataFromBackupData(
        snapshotData,
        pulledDb,
      );
      expect(repaired, greaterThanOrEqualTo(4));

      final acc = await (pulledDb.select(pulledDb.accounts)
            ..where((a) => a.id.equals('acc-custom-img')))
          .getSingle();
      expect(acc.name, 'SCB Private Updated Name');
      expect(acc.icon, startsWith('data:image/png;base64,'));
      expect(acc.isDefault, isTrue);

      final cat = await (pulledDb.select(pulledDb.categories)
            ..where((c) => c.id.equals('cat-coffee-custom')))
          .getSingle();
      expect(cat.icon, 'local_cafe');
      // Existing non-null color from cloud/local must NOT be overwritten
      expect(cat.color, '#112233');

      final portfolios = await pulledDb.select(pulledDb.investmentPortfolios).get();
      expect(portfolios.map((p) => p.id), contains('port-longterm'));

      final asset = await (pulledDb.select(pulledDb.assets)
            ..where((a) => a.id.equals('asset-nvda')))
          .getSingle();
      expect(asset.portfolioId, 'port-longterm');
      expect(asset.icon, 'trending_up');
    });
  });
}
