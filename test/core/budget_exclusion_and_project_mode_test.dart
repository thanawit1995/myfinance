import 'dart:io';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';
import 'package:myfinance/features/budget/data/special_project_mode_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite3;

void main() {
  group('Schema v14 Migration & CategoriesDao Exclusion', () {
    test('Upgrades v13 database to v14 adding exclude_from_budget without data loss', () async {
      final tempDir = Directory.systemTemp.createTempSync('myfinance_v13_');
      final dbFile = File('${tempDir.path}/test_v13.sqlite');
      addTearDown(() async {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });

      // 1. Initialize full schema and insert a custom category, then close
      final initialDb = AppDatabase.forTesting(NativeDatabase(dbFile));
      final now = DateTime(2026, 12, 1);
      await initialDb.categoriesDao.createCategory(
        CategoriesCompanion.insert(
          id: 'cat-v13-util',
          nameTh: 'ค่าน้ำค่าไฟทดสอบ',
          nameEn: 'Test Utilities',
          categoryType: 'expense',
          createdAt: now,
          updatedAt: now,
        ),
      );
      await initialDb.close();

      // 2. Downgrade categories table to v13 shape (without exclude_from_budget) and set user_version = 13
      final rawDb = sqlite3.sqlite3.open(dbFile.path);
      rawDb.execute('PRAGMA foreign_keys = OFF;');
      rawDb.execute('''
        CREATE TABLE categories_v13 (
          id TEXT PRIMARY KEY NOT NULL,
          name_th TEXT NOT NULL,
          name_en TEXT NOT NULL,
          category_type TEXT NOT NULL,
          parent_id TEXT,
          tax_income_type TEXT,
          icon TEXT,
          color TEXT,
          is_system INTEGER NOT NULL DEFAULT 0,
          is_active INTEGER NOT NULL DEFAULT 1,
          created_at INTEGER NOT NULL,
          updated_at INTEGER NOT NULL,
          deleted_at INTEGER,
          sync_version INTEGER NOT NULL DEFAULT 1,
          sort_order INTEGER NOT NULL DEFAULT 0
        );
      ''');
      rawDb.execute('''
        INSERT INTO categories_v13 (id, name_th, name_en, category_type, parent_id, tax_income_type, icon, color, is_system, is_active, created_at, updated_at, deleted_at, sync_version, sort_order)
        SELECT id, name_th, name_en, category_type, parent_id, tax_income_type, icon, color, is_system, is_active, created_at, updated_at, deleted_at, sync_version, sort_order FROM categories;
      ''');
      rawDb.execute('DROP TABLE categories;');
      rawDb.execute('ALTER TABLE categories_v13 RENAME TO categories;');
      rawDb.execute('PRAGMA user_version = 13;');
      rawDb.execute('PRAGMA foreign_keys = ON;');
      rawDb.dispose();

      // 3. Reopen via AppDatabase -> triggers real onUpgrade (13 -> 14)
      final db = AppDatabase.forTesting(NativeDatabase(dbFile));
      addTearDown(() async => db.close());

      final cats = await db.categoriesDao.getAllCategories();
      final util = cats.firstWhere((c) => c.id == 'cat-v13-util');
      expect(util.nameTh, equals('ค่าน้ำค่าไฟทดสอบ'));
      expect(util.excludeFromBudget, isFalse);

      await db.categoriesDao.setExcludeFromBudget(util.id, true);
      final updated = await db.categoriesDao.getCategoryById(util.id);
      expect(updated?.excludeFromBudget, isTrue);
      expect(updated?.syncVersion, equals(2));
    });

    test('bulkUpdateExcludeFromBudget updates only changed rows and increments syncVersion', () async {
      final db = AppDatabase.forTesting(inMemoryConnection());
      addTearDown(() async => db.close());

      final cats = await db.categoriesDao.getActiveCategories('expense');
      final util = cats.firstWhere((c) => c.nameTh == 'สาธารณูปโภค');
      final food = cats.firstWhere((c) => c.nameTh == 'อาหารและเครื่องดื่ม');

      final initialUtilVersion = util.syncVersion;
      final initialFoodVersion = food.syncVersion;

      await db.categoriesDao.bulkUpdateExcludeFromBudget({
        util.id: true,
        food.id: false, // unchanged
      });

      final utilAfter = await db.categoriesDao.getCategoryById(util.id);
      final foodAfter = await db.categoriesDao.getCategoryById(food.id);

      expect(utilAfter?.excludeFromBudget, isTrue);
      expect(utilAfter?.syncVersion, equals(initialUtilVersion + 1));
      expect(foodAfter?.excludeFromBudget, isFalse);
      expect(foodAfter?.syncVersion, equals(initialFoodVersion));
    });
  });

  group('BudgetsDao.getMonthlyBudgetOverview Unified Calculation', () {
    late AppDatabase db;

    setUp(() {
      db = AppDatabase.forTesting(inMemoryConnection());
    });

    tearDown(() async {
      await db.close();
    });

    test('Excludes Fix Cost categories & special project expenses, while counting unbudgeted variable expenses', () async {
      final scb = (await db.accountsDao.getActiveAccounts())
          .firstWhere((a) => a.name == 'SCB');
      final expCats = await db.categoriesDao.getActiveCategories('expense');
      final foodCat = expCats.firstWhere((c) => c.nameTh == 'อาหารและเครื่องดื่ม');
      final utilCat = expCats.firstWhere((c) => c.nameTh == 'สาธารณูปโภค');
      final insCat = expCats.firstWhere((c) => c.nameTh == 'เบี้ยประกันชีวิตและออมทรัพย์');
      final shopCat = expCats.firstWhere((c) => c.nameTh == 'ช้อปปิ้ง');

      // Mark Utilities and Insurance as excluded (Fix Cost)
      await db.categoriesDao.bulkUpdateExcludeFromBudget({
        utilCat.id: true,
        insCat.id: true,
      });

      // Set budget for Food = 8,000 THB, and even if Utilities had a budget 2,000 THB, it must be ignored once excluded
      await db.budgetsDao.setBudget(categoryId: foodCat.id, limitSatang: 800000);
      await db.budgetsDao.setBudget(categoryId: utilCat.id, limitSatang: 200000);

      // Create an active Special Project
      final now = DateTime.now();
      final projectStart = DateTime(now.year, now.month, 1);
      final projectEnd = DateTime(now.year, now.month, 28);
      await db.projectsDao.createProject(
        ProjectsCompanion.insert(
          id: 'proj-japan',
          name: 'ทริปญี่ปุ่น',
          targetBudgetSatang: 5000000,
          startDate: projectStart,
          endDate: projectEnd,
          createdAt: now,
          updatedAt: now,
        ),
      );

      final day5 = DateTime(now.year, now.month, 5);

      // 1. Food expense (budgeted, non-excluded): 1,500 THB -> COUNTED
      await db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          id: 'tx-food-1',
          transactionType: 'expense',
          sourceAccountId: Value(scb.id),
          categoryId: Value(foodCat.id),
          amountOriginalSatang: 150000,
          currencyCode: 'THB',
          amountThbSatang: 150000,
          transactionDate: day5,
          createdAt: day5,
          updatedAt: day5,
        ),
      );

      // 2. Shopping expense (unbudgeted, non-excluded): 2,000 THB -> COUNTED (option 3ก)
      await db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          id: 'tx-shop-1',
          transactionType: 'expense',
          sourceAccountId: Value(scb.id),
          categoryId: Value(shopCat.id),
          amountOriginalSatang: 200000,
          currencyCode: 'THB',
          amountThbSatang: 200000,
          transactionDate: day5,
          createdAt: day5,
          updatedAt: day5,
        ),
      );

      // 3. Uncategorized expense (non-excluded): 300 THB -> COUNTED
      await db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          id: 'tx-uncat-1',
          transactionType: 'expense',
          sourceAccountId: Value(scb.id),
          categoryId: const Value(null),
          amountOriginalSatang: 30000,
          currencyCode: 'THB',
          amountThbSatang: 30000,
          transactionDate: day5,
          createdAt: day5,
          updatedAt: day5,
        ),
      );

      // 4. Utilities expense (excluded Fix Cost): 2,500 THB -> EXCLUDED
      await db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          id: 'tx-util-1',
          transactionType: 'expense',
          sourceAccountId: Value(scb.id),
          categoryId: Value(utilCat.id),
          amountOriginalSatang: 250000,
          currencyCode: 'THB',
          amountThbSatang: 250000,
          transactionDate: day5,
          createdAt: day5,
          updatedAt: day5,
        ),
      );

      // 5. Annual Insurance premium (excluded Fix Cost): 30,000 THB -> EXCLUDED
      await db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          id: 'tx-ins-1',
          transactionType: 'expense',
          sourceAccountId: Value(scb.id),
          categoryId: Value(insCat.id),
          amountOriginalSatang: 3000000,
          currencyCode: 'THB',
          amountThbSatang: 3000000,
          transactionDate: day5,
          createdAt: day5,
          updatedAt: day5,
        ),
      );

      // 6. Food tagged with Special Project: 4,000 THB -> EXCLUDED (Option A)
      await db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          id: 'tx-proj-food',
          transactionType: 'expense',
          sourceAccountId: Value(scb.id),
          categoryId: Value(foodCat.id),
          tag: const Value('project:proj-japan'),
          amountOriginalSatang: 400000,
          currencyCode: 'THB',
          amountThbSatang: 400000,
          transactionDate: day5,
          createdAt: day5,
          updatedAt: day5,
        ),
      );

      // 7. Investment buy: 10,000 THB -> IGNORED completely from both counted and excluded
      await db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          id: 'tx-invest-1',
          transactionType: 'expense',
          sourceAccountId: Value(scb.id),
          categoryId: const Value('cat-exp-0000-4000-8000-000000000099'),
          tag: const Value('investment_buy:aapl'),
          amountOriginalSatang: 1000000,
          currencyCode: 'THB',
          amountThbSatang: 1000000,
          transactionDate: day5,
          createdAt: day5,
          updatedAt: day5,
        ),
      );

      final overview = await db.budgetsDao.getMonthlyBudgetOverview(
        now.year,
        now.month,
        upToDay: 10,
      );

      // Only Food budget (8,000 THB) is included; excluded Utilities budget is ignored
      expect(overview.totalBudgetLimitSatang, equals(800000));
      expect(overview.budgetedCategories.length, equals(1));
      expect(overview.budgetedCategories.first.spentSatang, equals(150000));

      // Counted spent = Food (1,500) + Shopping (2,000) + Uncategorized (300) = 3,800 THB
      expect(overview.totalCountedSpentSatang, equals(380000));
      expect(overview.remainingBudgetSatang, equals(420000)); // 8,000 - 3,800

      // Reconciliation invariant: budgeted + unbudgeted == totalCountedSpentSatang
      final budgetedSum = overview.budgetedCategories.fold<int>(0, (s, b) => s + b.spentSatang);
      final unbudgetedSum = overview.unbudgetedCategories.fold<int>(0, (s, u) => s + u.spentSatang);
      expect(budgetedSum + unbudgetedSum, equals(overview.totalCountedSpentSatang));
      expect(overview.unbudgetedCategories.length, equals(2));

      // Excluded spent = Utilities (2,500) + Insurance (30,000) + Project (4,000) = 36,500 THB
      expect(overview.totalCategoryExcludedSpentSatang, equals(3250000));
      expect(overview.totalProjectExcludedSpentSatang, equals(400000));
      expect(overview.totalExcludedSpentSatang, equals(3650000));
      expect(overview.excludedCategoryCount, equals(2));

      // Daily counted expenses for day 5 only includes counted (3,800 THB)
      expect(overview.dailyCountedExpenses[5], equals(380000));

      // Run-rate forecast uses counted monthly expense (3,800 THB), not 40,300 THB
      final forecast = await db.financialHealthDao.getRunRateForecast();
      expect(forecast.monthlyBudgetLimitSatang, equals(800000));
    });
  });

  group('SpecialProjectModeNotifier Persistence', () {
    test('Persists state across simulated app restarts and turns off only when disabled or deleted', () async {
      SharedPreferences.setMockInitialValues({});

      final notifier1 = SpecialProjectModeNotifier();
      await notifier1.ensureLoaded();
      expect(notifier1.state.isEnabled, isFalse);
      expect(notifier1.state.activeProjectId, isNull);

      await notifier1.enable('proj-1');
      expect(notifier1.state.isEnabled, isTrue);
      expect(notifier1.state.activeProjectId, equals('proj-1'));

      // Simulate app restart by creating a new notifier reading from the same SharedPreferences
      final notifier2 = SpecialProjectModeNotifier();
      await notifier2.ensureLoaded();
      expect(notifier2.state.isEnabled, isTrue);
      expect(notifier2.state.activeProjectId, equals('proj-1'));

      // Switch project
      await notifier2.switchProject('proj-2');
      final notifier3 = SpecialProjectModeNotifier();
      await notifier3.ensureLoaded();
      expect(notifier3.state.isEnabled, isTrue);
      expect(notifier3.state.activeProjectId, equals('proj-2'));

      // Validate against active projects when proj-2 still exists
      final now = DateTime(2026, 12, 10);
      await notifier3.validateAgainstActiveProjects([
        Project(
          id: 'proj-2',
          name: 'Trip',
          targetBudgetSatang: 100000,
          startDate: now,
          endDate: now,
          isActive: true,
          createdAt: now,
          updatedAt: now,
          syncVersion: 1,
        ),
      ]);
      expect(notifier3.state.isEnabled, isTrue);

      // Disable explicitly
      await notifier3.disable();
      final notifier4 = SpecialProjectModeNotifier();
      await notifier4.ensureLoaded();
      expect(notifier4.state.isEnabled, isFalse);

      // Re-enable then simulate project deletion -> auto-disables safely
      await notifier4.enable('proj-deleted');
      await notifier4.validateAgainstActiveProjects([]);
      expect(notifier4.state.isEnabled, isFalse);
    });
  });
}
