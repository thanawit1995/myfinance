import 'package:drift/drift.dart' hide isNotNull, isNull, Column;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';
import 'package:myfinance/core/database/daos/projects_dao.dart';
import 'package:myfinance/core/database/database_provider.dart';
import 'package:myfinance/core/theme/lumi_theme.dart';
import 'package:myfinance/core/theme/vault_theme.dart';
import 'package:myfinance/core/widgets/vault_add_sheet.dart';
import 'package:myfinance/features/budget/data/special_project_mode_provider.dart';
import 'package:myfinance/features/budget/presentation/budget_screen.dart';
import 'package:myfinance/features/categories/presentation/category_form_dialog.dart';
import 'package:myfinance/features/home/presentation/widgets/lumi/budget_hero_card.dart';
import 'package:myfinance/features/home/presentation/widgets/lumi/lumi_desktop_layout.dart';
import 'package:myfinance/features/home/presentation/widgets/special_project_hero_card.dart';
import 'package:myfinance/features/transactions/presentation/quick_add_screen.dart';
import 'package:myfinance/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('th', null);
    await initializeDateFormatting('th_TH', null);
    await initializeDateFormatting('en_US', null);
  });

  Widget wrapWithTheme(
    Widget child, {
    required ThemeData theme,
    AppDatabase? db,
    SpecialProjectModeNotifier? spNotifier,
  }) {
    return ProviderScope(
      overrides: [
        if (db != null) databaseProvider.overrideWithValue(db),
        if (spNotifier != null) specialProjectModeProvider.overrideWith((_) => spNotifier),
      ],
      child: MaterialApp(
        theme: theme,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('th'), Locale('en')],
        locale: const Locale('th'),
        home: child,
      ),
    );
  }

  Future<AppDatabase> createTestDbWithData() async {
    final db = AppDatabase.forTesting(inMemoryConnection());
    final now = DateTime.now();
    final day5 = DateTime(now.year, now.month, 5);

    final scb = (await db.accountsDao.getActiveAccounts())
        .firstWhere((a) => a.name == 'SCB');
    final expCats = await db.categoriesDao.getActiveCategories('expense');
    final foodCat = expCats.firstWhere((c) => c.nameTh == 'อาหารและเครื่องดื่ม');
    final utilCat = expCats.firstWhere((c) => c.nameTh == 'สาธารณูปโภค');
    final shopCat = expCats.firstWhere((c) => c.nameTh == 'ช้อปปิ้ง');

    await db.categoriesDao.setExcludeFromBudget(utilCat.id, true);
    await db.budgetsDao.setBudget(categoryId: foodCat.id, limitSatang: 800000);

    await db.transactionsDao.insertTransaction(
      TransactionsCompanion.insert(
        id: 'ui-tx-food',
        transactionType: 'expense',
        sourceAccountId: Value(scb.id),
        categoryId: Value(foodCat.id),
        amountOriginalSatang: 120000,
        currencyCode: 'THB',
        amountThbSatang: 120000,
        transactionDate: day5,
        createdAt: day5,
        updatedAt: day5,
      ),
    );

    await db.transactionsDao.insertTransaction(
      TransactionsCompanion.insert(
        id: 'ui-tx-shop',
        transactionType: 'expense',
        sourceAccountId: Value(scb.id),
        categoryId: Value(shopCat.id),
        amountOriginalSatang: 50000,
        currencyCode: 'THB',
        amountThbSatang: 50000,
        transactionDate: day5,
        createdAt: day5,
        updatedAt: day5,
      ),
    );

    await db.transactionsDao.insertTransaction(
      TransactionsCompanion.insert(
        id: 'ui-tx-util',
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

    await db.projectsDao.createProject(
      ProjectsCompanion.insert(
        id: 'proj-trip',
        name: 'ทริปเชียงใหม่',
        targetBudgetSatang: 2000000,
        startDate: DateTime(now.year, now.month, 1),
        endDate: DateTime(now.year, now.month, 28),
        icon: const Value('flight'),
        createdAt: now,
        updatedAt: now,
      ),
    );

    return db;
  }

  group('Home Hero & LumiDesktopLayout Excluded Summary & Special Project Hero Card', () {
    final themes = <String, ThemeData>{
      'VAULT Light': VaultTheme.lightTheme,
      'VAULT Dark': VaultTheme.darkTheme,
      'Lumi Light': LumiTheme.lightTheme,
      'Lumi Dark': LumiTheme.darkTheme,
    };

    for (final entry in themes.entries) {
      for (final size in const [Size(390, 844), Size(1280, 900)]) {
        testWidgets(
          'BudgetHeroCard & SpecialProjectHeroCard render cleanly (${entry.key}, ${size.width.toInt()}x${size.height.toInt()})',
          (tester) async {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1.0;
            addTearDown(tester.view.resetPhysicalSize);

            final now = DateTime.now();
            final projectStatus = ProjectStatus(
              project: Project(
                id: 'proj-trip',
                name: 'ทริปเชียงใหม่',
                targetBudgetSatang: 2000000,
                startDate: DateTime(now.year, now.month, 1),
                endDate: DateTime(now.year, now.month, 28),
                icon: 'beach_access',
                isActive: true,
                createdAt: now,
                updatedAt: now,
                syncVersion: 1,
              ),
              spentSatang: 500000,
              remainingSatang: 1500000,
              percentUsed: 0.25,
              daysLeft: 12,
              transactions: const [],
            );

            final activeBundle = LumiHomeDataBundle(
              netWorthSatang: 50000000,
              momChangePercent: 3.2,
              cashFlowMonthSatang: 1000000,
              totalIncomeSatang: 4000000,
              totalExpenseSatang: 3000000,
              countedBudgetExpenseSatang: 500000,
              excludedExpenseSatang: 2500000,
              activeSpecialProjectName: 'ทริปเชียงใหม่',
              activeSpecialProjectStatus: projectStatus,
              remainingBudgetSatang: 500000,
              totalBudgetSatang: 1000000,
              portfolioValueSatang: 10000000,
              portfolioReturnPercent: 5.0,
              creditCardCurrentDebtSatang: 0,
              creditCardNextCloseText: 'ไม่มีหนี้ค้างชำระ',
              recentTransactions: const [],
              attentionMessage: 'ใช้เงินได้วันละ ฿500',
              attentionIsWarning: false,
            );

            await tester.pumpWidget(
              wrapWithTheme(
                Scaffold(
                  body: LumiDesktopLayout(
                    data: activeBundle,
                    headerWidget: const Text('Header'),
                    onNavigateToBudget: () {},
                    onNavigateToMoney: () {},
                    onNavigateToInvest: () {},
                    onNavigateToCreditCards: () {},
                    onNavigateToPlan: () {},
                    onViewMonthlySummary: () {},
                    onAddTransaction: () {},
                  ),
                ),
                theme: entry.value,
              ),
            );
            await tester.pumpAndSettle();

            expect(find.byType(BudgetHeroCard), findsOneWidget);
            expect(find.byType(SpecialProjectHeroCard), findsOneWidget);
            expect(find.byKey(const Key('home_special_project_hero_card')), findsOneWidget);
            expect(find.text('ทริปเชียงใหม่'), findsOneWidget);
            expect(find.text('฿15,000.00'), findsOneWidget);
            expect(find.textContaining('ไม่รวมรายการคงที่/โครงการ'), findsOneWidget);
            expect(find.text('กำลังอยู่ในโหมดโครงการพิเศษ'), findsNothing);
            expect(tester.takeException(), isNull);

            // When Special Project Mode is off (status == null), hero card is hidden
            const inactiveBundle = LumiHomeDataBundle(
              netWorthSatang: 50000000,
              momChangePercent: 3.2,
              cashFlowMonthSatang: 1000000,
              totalIncomeSatang: 4000000,
              totalExpenseSatang: 3000000,
              countedBudgetExpenseSatang: 500000,
              excludedExpenseSatang: 2500000,
              activeSpecialProjectName: null,
              activeSpecialProjectStatus: null,
              remainingBudgetSatang: 500000,
              totalBudgetSatang: 1000000,
              portfolioValueSatang: 10000000,
              portfolioReturnPercent: 5.0,
              creditCardCurrentDebtSatang: 0,
              creditCardNextCloseText: 'ไม่มีหนี้ค้างชำระ',
              recentTransactions: [],
              attentionMessage: 'ใช้เงินได้วันละ ฿500',
              attentionIsWarning: false,
            );
            await tester.pumpWidget(
              wrapWithTheme(
                Scaffold(
                  body: LumiDesktopLayout(
                    data: inactiveBundle,
                    headerWidget: const Text('Header'),
                    onNavigateToBudget: () {},
                    onNavigateToMoney: () {},
                    onNavigateToInvest: () {},
                    onNavigateToCreditCards: () {},
                    onNavigateToPlan: () {},
                    onViewMonthlySummary: () {},
                    onAddTransaction: () {},
                  ),
                ),
                theme: entry.value,
              ),
            );
            await tester.pumpAndSettle();
            expect(find.byKey(const Key('home_special_project_hero_card')), findsNothing);
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  });

  group('BudgetScreen Special Projects Tab, Icon Customization & VaultAddSheet', () {
    testWidgets('Removes mode toggles from BudgetScreen & VaultAddSheet and persists chosen project icon',
        (tester) async {
      SharedPreferences.setMockInitialValues({
        SpecialProjectModeNotifier.keyEnabled: true,
        SpecialProjectModeNotifier.keyProjectId: 'proj-trip',
      });
      final db = await createTestDbWithData();
      final spNotifier = SpecialProjectModeNotifier();
      await spNotifier.ensureLoaded();

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        wrapWithTheme(
          const BudgetScreen(),
          theme: LumiTheme.lightTheme,
          db: db,
          spNotifier: spNotifier,
        ),
      );
      await tester.pumpAndSettle();

      // Verify unbudgeted section and excluded summary appear
      expect(find.text('หมวดอื่นๆ ที่ยังไม่ตั้งงบ'), findsOneWidget);
      expect(find.text('ช้อปปิ้ง'), findsOneWidget);
      expect(find.textContaining('ไม่รวมรายการคงที่/โครงการ'), findsOneWidget);
      expect(find.textContaining('รายการที่ละเว้นในเดือนนี้'), findsOneWidget);

      // Open Excluded Categories Modal
      await tester.tap(find.byTooltip('หมวดที่ละเว้น'));
      await tester.pumpAndSettle();
      expect(find.text('ตั้งค่าหมวดหมู่ที่ละเว้น (Fix Cost)'), findsOneWidget);
      await tester.tap(find.text('ยกเลิก'));
      await tester.pumpAndSettle();

      // Switch to Special Projects Tab -> verify mode switch card & badges are removed
      await tester.tap(find.text('โครงการพิเศษ'));
      await tester.pumpAndSettle();

      expect(find.text('โหมดโครงการพิเศษ'), findsNothing);
      expect(find.text('ใช้งานโหมดนี้อยู่'), findsNothing);
      expect(find.text('ทริปเชียงใหม่'), findsOneWidget);

      // Expand project tile -> verify inline 'เปิดโหมด' / 'ปิดโหมด' toggle is absent
      await tester.tap(find.text('ทริปเชียงใหม่'));
      await tester.pumpAndSettle();
      expect(find.text('เปิดโหมด'), findsNothing);
      expect(find.text('ปิดโหมด'), findsNothing);

      // Edit project -> select a custom icon (beach_access) and save
      await tester.tap(find.byTooltip('แก้ไขโครงการ'));
      await tester.pumpAndSettle();
      expect(find.text('ไอคอนโครงการ'), findsOneWidget);
      await tester.tap(find.byKey(const Key('project_icon_option_beach_access')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('บันทึก'));
      await tester.pumpAndSettle();

      final updated = await db.projectsDao.getProjectById('proj-trip');
      expect(updated?.icon, 'beach_access');

      // VaultAddSheet should NOT display Special Project Mode banner / turn-off button even when enabled
      await tester.pumpWidget(
        wrapWithTheme(
          const Scaffold(body: VaultAddSheet()),
          theme: VaultTheme.lightTheme,
          db: db,
          spNotifier: spNotifier,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('ปิดโหมด'), findsNothing);
      expect(find.textContaining('โหมดโครงการพิเศษ'), findsNothing);
      expect(tester.takeException(), isNull);

      await db.close();
    });
  });

  group('QuickAddScreen Special Project Mode UI Transformation', () {
    for (final entry in {
      'Light': VaultTheme.lightTheme,
      'Dark': VaultTheme.darkTheme,
    }.entries) {
      testWidgets('Transforms QuickAddScreen via floating airplane mode, switches projects, and formats commas (${entry.key})',
          (tester) async {
        SharedPreferences.setMockInitialValues({
          SpecialProjectModeNotifier.keyEnabled: true,
          SpecialProjectModeNotifier.keyProjectId: 'proj-trip',
        });
        final db = await createTestDbWithData();
        final spNotifier = SpecialProjectModeNotifier();
        await spNotifier.ensureLoaded();

        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          wrapWithTheme(
            const QuickAddScreen(initialType: 'expense', isModal: true),
            theme: entry.value,
            db: db,
            spNotifier: spNotifier,
          ),
        );
        await tester.pumpAndSettle();

        // Sky+clouds background, compact tappable project pill, floating airplane button & save button
        expect(find.byKey(const Key('quick_add_sky_clouds_bg')), findsOneWidget);
        expect(find.byKey(const Key('quick_add_project_picker_pill')), findsOneWidget);
        expect(find.byKey(const Key('quick_add_airplane_mode_btn')), findsOneWidget);
        expect(find.text('ทริปเชียงใหม่'), findsOneWidget);
        expect(find.text('บันทึกลงโครงการ: ทริปเชียงใหม่'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Comma formatting works cleanly on 6/7-digit amounts
        await tester.enterText(find.byType(TextField).first, '1234567');
        await tester.pumpAndSettle();
        final amountField = tester.widget<TextField>(find.byType(TextField).first);
        expect(amountField.controller?.text, '1,234,567');

        // Tap project name pill -> opens bottom sheet to switch or exit
        await tester.tap(find.byKey(const Key('quick_add_project_picker_pill')));
        await tester.pumpAndSettle();
        expect(find.text('สลับโครงการ'), findsOneWidget);
        await tester.tap(find.text('ทริปเชียงใหม่').last);
        await tester.pumpAndSettle();

        // Tap floating airplane button -> plays diagonal flight animation & returns to normal mode
        await tester.tap(find.byKey(const Key('quick_add_airplane_mode_btn')));
        await tester.pumpAndSettle();

        expect(spNotifier.state.isEnabled, isFalse);
        expect(find.text('บันทึกรายการ'), findsOneWidget);
        expect(find.byKey(const Key('quick_add_project_picker_pill')), findsNothing);

        await db.close();
      });
    }
  });

  group('CategoryFormDialog Exclude From Budget Switch', () {
    testWidgets('Displays and persists excludeFromBudget toggle for expense categories', (tester) async {
      final db = AppDatabase.forTesting(inMemoryConnection());
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        wrapWithTheme(
          const Scaffold(
            body: CategoryFormDialog(initialType: 'expense'),
          ),
          theme: VaultTheme.darkTheme,
          db: db,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ละเว้นจากงบประมาณรายเดือน (Fix Cost)'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField).first, 'ค่าภาษีประจำปี');
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();

      await tester.tap(find.text('สร้างหมวดหมู่'));
      await tester.pumpAndSettle();

      final allCats = await db.categoriesDao.getAllCategories();
      final created = allCats.firstWhere((c) => c.nameTh == 'ค่าภาษีประจำปี');
      expect(created.excludeFromBudget, isTrue);

      await db.close();
    });
  });
}
