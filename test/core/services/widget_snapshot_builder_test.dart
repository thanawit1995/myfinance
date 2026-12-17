import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';
import 'package:myfinance/core/services/widget_service.dart';
import 'package:myfinance/core/services/widget_snapshot_builder.dart';
import 'package:myfinance/features/budget/data/special_project_mode_provider.dart';

void main() {
  group('WidgetSnapshotBuilder', () {
    test('formatCompactBaht formats integer satang accurately', () {
      expect(WidgetSnapshotBuilder.formatCompactBaht(0), '฿0');
      expect(WidgetSnapshotBuilder.formatCompactBaht(42000), '฿420');
      expect(WidgetSnapshotBuilder.formatCompactBaht(42050), '฿420.50');
      expect(WidgetSnapshotBuilder.formatCompactBaht(1755000), '฿17,550');
      expect(WidgetSnapshotBuilder.formatCompactBaht(-185000), '-฿1,850');
      expect(WidgetSnapshotBuilder.formatCompactBaht(123456700), '฿1,234,567');
    });

    test('builds monthly budget snapshot excluding Fix Cost and investment buys',
        () async {
      final db = AppDatabase.forTesting(inMemoryConnection());
      addTearDown(db.close);

      final now = DateTime(2026, 12, 17, 15, 0);
      await db.into(db.accounts).insert(
            AccountsCompanion.insert(
              id: 'acc-main',
              name: 'Main Bank',
              accountType: 'bank',
              currencyCode: 'THB',
              isDomestic: true,
              createdAt: now,
              updatedAt: now,
            ),
          );
      await db.into(db.categories).insert(
            CategoriesCompanion.insert(
              id: 'cat-food',
              nameTh: 'อาหาร',
              nameEn: 'Food',
              categoryType: 'expense',
              createdAt: now,
              updatedAt: now,
            ),
          );
      await db.into(db.categories).insert(
            CategoriesCompanion.insert(
              id: 'cat-fix',
              nameTh: 'ค่าเช่าบ้าน',
              nameEn: 'Rent',
              categoryType: 'expense',
              excludeFromBudget: const Value(true),
              createdAt: now,
              updatedAt: now,
            ),
          );

      // Monthly budget 30,000 THB (3,000,000 satang)
      await db.budgetsDao.setBudget(
        categoryId: 'cat-food',
        limitSatang: 3000000,
      );

      // Prior day expense in Dec 2026: 17,130 THB
      await db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          id: 'tx-prev',
          transactionType: 'expense',
          sourceAccountId: const Value('acc-main'),
          categoryId: const Value('cat-food'),
          amountOriginalSatang: 1713000,
          currencyCode: 'THB',
          fxRate: const Value('1.000000'),
          amountThbSatang: 1713000,
          transactionDate: DateTime(2026, 12, 10, 12, 0),
          note: const Value('ซูเปอร์มาร์เก็ต'),
          createdAt: now,
          updatedAt: now,
        ),
      );

      // Today's 2 expenses: 85 THB coffee + 335 THB lunch = 420 THB
      await db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          id: 'tx-today-1',
          transactionType: 'expense',
          sourceAccountId: const Value('acc-main'),
          categoryId: const Value('cat-food'),
          amountOriginalSatang: 8500,
          currencyCode: 'THB',
          fxRate: const Value('1.000000'),
          amountThbSatang: 8500,
          transactionDate: DateTime(2026, 12, 17, 9, 30),
          note: const Value('กาแฟ [accrued]'),
          createdAt: now,
          updatedAt: now,
        ),
      );
      await db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          id: 'tx-today-2',
          transactionType: 'expense',
          sourceAccountId: const Value('acc-main'),
          categoryId: const Value('cat-food'),
          amountOriginalSatang: 33500,
          currencyCode: 'THB',
          fxRate: const Value('1.000000'),
          amountThbSatang: 33500,
          transactionDate: DateTime(2026, 12, 17, 12, 30),
          note: const Value('ข้าวเที่ยง'),
          createdAt: now,
          updatedAt: now,
        ),
      );

      // Fix cost expense (excluded from monthly budget total)
      await db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          id: 'tx-fix',
          transactionType: 'expense',
          sourceAccountId: const Value('acc-main'),
          categoryId: const Value('cat-fix'),
          amountOriginalSatang: 1000000,
          currencyCode: 'THB',
          fxRate: const Value('1.000000'),
          amountThbSatang: 1000000,
          transactionDate: DateTime(2026, 12, 5, 10, 0),
          note: const Value('ค่าเช่า'),
          createdAt: now,
          updatedAt: now,
        ),
      );

      final snapTh = await WidgetService.buildSnapshotFromDatabase(
        budgetsDao: db.budgetsDao,
        transactionsDao: db.transactionsDao,
        categoriesDao: db.categoriesDao,
        projectsDao: db.projectsDao,
        specialProjectState: const SpecialProjectModeState(),
        isThai: true,
        now: now,
      );

      expect(snapTh.isSpecialProject, isFalse);
      expect(snapTh.todaySpentSatang, 42000);
      expect(snapTh.todayAmountText, '฿420');
      expect(snapTh.spentSatang, 1755000);
      expect(snapTh.budgetSatang, 3000000);
      expect(snapTh.remainingSatang, 1245000);
      expect(snapTh.percentUsed, 58);
      expect(snapTh.health, WidgetBudgetHealth.normal);
      expect(snapTh.headerBadgeText, 'งบเดือน ธ.ค. 2026');
      expect(snapTh.spentBudgetText, '฿17,550 / ฿30,000');
      expect(snapTh.remainingSubtleText, 'คงเหลือ ฿12,450');
      expect(snapTh.statusPillText, 'เหลือ 42%');
      expect(snapTh.recentItems.length, 2);
      expect(snapTh.recentItems[0].title, 'ข้าวเที่ยง');
      expect(snapTh.recentItems[0].amountText, '฿335');
      expect(snapTh.recentItems[1].title, 'กาแฟ');
      expect(snapTh.recentItems[1].amountText, '฿85');

      final snapEn = await WidgetService.buildSnapshotFromDatabase(
        budgetsDao: db.budgetsDao,
        transactionsDao: db.transactionsDao,
        categoriesDao: db.categoriesDao,
        projectsDao: db.projectsDao,
        specialProjectState: const SpecialProjectModeState(),
        isThai: false,
        now: now,
      );
      expect(snapEn.headerBadgeText, 'Budget Dec 2026');
      expect(snapEn.todayLabel, 'Spent today');
      expect(snapEn.remainingSubtleText, 'Left ฿12,450');
    });

    test('detects warning (>=80%) and over-budget states cleanly', () async {
      final db = AppDatabase.forTesting(inMemoryConnection());
      addTearDown(db.close);

      final now = DateTime(2026, 12, 17, 10, 0);
      await db.into(db.accounts).insert(
            AccountsCompanion.insert(
              id: 'acc-1',
              name: 'Bank',
              accountType: 'bank',
              currencyCode: 'THB',
              isDomestic: true,
              createdAt: now,
              updatedAt: now,
            ),
          );
      await db.into(db.categories).insert(
            CategoriesCompanion.insert(
              id: 'cat-1',
              nameTh: 'ทั่วไป',
              nameEn: 'General',
              categoryType: 'expense',
              createdAt: now,
              updatedAt: now,
            ),
          );
      await db.budgetsDao.setBudget(
        categoryId: 'cat-1',
        limitSatang: 1000000, // 10,000 THB
      );
      await db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          id: 'tx-warn',
          transactionType: 'expense',
          sourceAccountId: const Value('acc-1'),
          categoryId: const Value('cat-1'),
          amountOriginalSatang: 860000,
          currencyCode: 'THB',
          fxRate: const Value('1.000000'),
          amountThbSatang: 860000,
          transactionDate: now,
          createdAt: now,
          updatedAt: now,
        ),
      );

      final warnSnap = await WidgetService.buildSnapshotFromDatabase(
        budgetsDao: db.budgetsDao,
        transactionsDao: db.transactionsDao,
        categoriesDao: db.categoriesDao,
        projectsDao: db.projectsDao,
        specialProjectState: const SpecialProjectModeState(),
        isThai: true,
        now: now,
      );
      expect(warnSnap.health, WidgetBudgetHealth.warning);
      expect(warnSnap.percentUsed, 86);
      expect(warnSnap.statusPillText, 'ใกล้หมด 14%');

      // Add 3,250 THB to exceed 10,000 THB budget (total 11,850 THB -> over 1,850)
      await db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          id: 'tx-over',
          transactionType: 'expense',
          sourceAccountId: const Value('acc-1'),
          categoryId: const Value('cat-1'),
          amountOriginalSatang: 325000,
          currencyCode: 'THB',
          fxRate: const Value('1.000000'),
          amountThbSatang: 325000,
          transactionDate: now,
          createdAt: now,
          updatedAt: now,
        ),
      );

      final overSnap = await WidgetService.buildSnapshotFromDatabase(
        budgetsDao: db.budgetsDao,
        transactionsDao: db.transactionsDao,
        categoriesDao: db.categoriesDao,
        projectsDao: db.projectsDao,
        specialProjectState: const SpecialProjectModeState(),
        isThai: true,
        now: now,
      );
      expect(overSnap.health, WidgetBudgetHealth.over);
      expect(overSnap.percentUsed, 100);
      expect(overSnap.statusPillText, 'เกินงบ!');
      expect(overSnap.remainingSubtleText, 'เกินงบ ฿1,850');
    });

    test('builds Special Project snapshot when Special Project Mode is active',
        () async {
      final db = AppDatabase.forTesting(inMemoryConnection());
      addTearDown(db.close);

      final now = DateTime(2026, 12, 17, 10, 0);
      await db.into(db.accounts).insert(
            AccountsCompanion.insert(
              id: 'acc-1',
              name: 'Travel Card',
              accountType: 'bank',
              currencyCode: 'THB',
              isDomestic: true,
              createdAt: now,
              updatedAt: now,
            ),
          );
      await db.projectsDao.createProject(
        ProjectsCompanion.insert(
          id: 'proj-jp',
          name: 'ทริปญี่ปุ่น',
          startDate: DateTime(2026, 12, 15),
          endDate: DateTime(2026, 12, 22),
          targetBudgetSatang: 3000000,
          createdAt: now,
          updatedAt: now,
        ),
      );

      await db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          id: 'tx-jp-1',
          transactionType: 'expense',
          sourceAccountId: const Value('acc-1'),
          amountOriginalSatang: 89000,
          currencyCode: 'THB',
          fxRate: const Value('1.000000'),
          amountThbSatang: 89000,
          transactionDate: now,
          tag: const Value('project:proj-jp'),
          note: const Value('ชินคันเซ็น'),
          createdAt: now,
          updatedAt: now,
        ),
      );

      final projSnap = await WidgetService.buildSnapshotFromDatabase(
        budgetsDao: db.budgetsDao,
        transactionsDao: db.transactionsDao,
        categoriesDao: db.categoriesDao,
        projectsDao: db.projectsDao,
        specialProjectState: const SpecialProjectModeState(
          isEnabled: true,
          activeProjectId: 'proj-jp',
          isLoaded: true,
        ),
        isThai: true,
        now: now,
      );

      expect(projSnap.isSpecialProject, isTrue);
      expect(projSnap.todayLabel, 'วันนี้ในทริป');
      expect(projSnap.todayAmountText, '฿890');
      expect(projSnap.headerBadgeText, contains('ทริปญี่ปุ่น'));
      expect(projSnap.recentItems.length, 1);
      expect(projSnap.recentItems[0].title, 'ชินคันเซ็น');
    });
  });
}
