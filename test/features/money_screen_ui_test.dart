import 'package:drift/drift.dart' hide isNotNull, isNull, Column;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';
import 'package:myfinance/core/database/database_provider.dart';
import 'package:myfinance/core/theme/lumi_theme.dart';
import 'package:myfinance/core/theme/vault_theme.dart';
import 'package:myfinance/features/money/presentation/money_screen.dart';
import 'package:myfinance/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<AppDatabase> createSeededMoneyDb() async {
    final db = AppDatabase.forTesting(inMemoryConnection());
    final now = DateTime.now();

    await db.into(db.accounts).insert(
          AccountsCompanion.insert(
            id: 'acc-main',
            name: 'บัญชีหลัก SCB',
            accountType: 'bank',
            currencyCode: 'THB',
            isDomestic: true,
            isDefault: const Value(true),
            createdAt: now,
            updatedAt: now,
          ),
        );
    await db.into(db.accounts).insert(
          AccountsCompanion.insert(
            id: 'acc-fcd',
            name: 'Dime! FCD',
            accountType: 'fcd',
            currencyCode: 'USD',
            isDomestic: true,
            createdAt: now,
            updatedAt: now,
          ),
        );
    await db.into(db.accounts).insert(
          AccountsCompanion.insert(
            id: 'acc-cc',
            name: 'KBank Platinum',
            accountType: 'credit_card',
            currencyCode: 'THB',
            isDomestic: true,
            closingDay: const Value(23),
            dueDay: const Value(10),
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
            id: 'cat-salary',
            nameTh: 'เงินเดือน',
            nameEn: 'Salary',
            categoryType: 'income',
            createdAt: now,
            updatedAt: now,
          ),
        );

    await db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            id: 'tx-food-1',
            transactionType: 'expense',
            amountOriginalSatang: 25000,
            currencyCode: 'THB',
            amountThbSatang: 25000,
            sourceAccountId: const Value('acc-main'),
            categoryId: const Value('cat-food'),
            transactionDate: now,
            note: const Value('อาหารกลางวัน'),
            createdAt: now,
            updatedAt: now,
          ),
        );
    await db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            id: 'tx-sal-1',
            transactionType: 'income',
            amountOriginalSatang: 5000000,
            currencyCode: 'THB',
            amountThbSatang: 5000000,
            destinationAccountId: const Value('acc-main'),
            categoryId: const Value('cat-salary'),
            transactionDate: now,
            note: const Value('เงินเดือนเข้า'),
            createdAt: now,
            updatedAt: now,
          ),
        );
    await db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            id: 'tx-accrued-1',
            transactionType: 'income',
            amountOriginalSatang: 500000,
            currencyCode: 'THB',
            amountThbSatang: 500000,
            destinationAccountId: const Value('acc-main'),
            categoryId: const Value('cat-salary'),
            transactionDate: now,
            workPeriod: Value('${now.year}-${now.month.toString().padLeft(2, '0')}'),
            isCleared: const Value(false),
            note: const Value('ค้างรับ P4P'),
            createdAt: now,
            updatedAt: now,
          ),
        );

    await db.into(db.budgets).insert(
          BudgetsCompanion.insert(
            id: 'budget-food',
            categoryId: 'cat-food',
            limitSatang: 600000,
            isActive: const Value(true),
            createdAt: now,
            updatedAt: now,
          ),
        );

    await db.into(db.projects).insert(
          ProjectsCompanion.insert(
            id: 'proj-jp',
            name: 'ทริปญี่ปุ่น',
            description: const Value('ทริปโตเกียวและโอซาก้า'),
            targetBudgetSatang: 3000000,
            startDate: now.subtract(const Duration(days: 5)),
            endDate: now.add(const Duration(days: 15)),
            isActive: const Value(true),
            createdAt: now,
            updatedAt: now,
          ),
        );

    return db;
  }

  Widget buildMoneyTestApp(AppDatabase db, ThemeData theme) {
    return ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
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
        home: const MoneyScreen(),
      ),
    );
  }

  Future<void> verifyAllThreeTabs(WidgetTester tester) async {
    // Tab 1: Transactions
    expect(tester.takeException(), isNull);
    expect(find.text('อาหารกลางวัน'), findsOneWidget);
    expect(find.text('รับเงิน'), findsOneWidget);

    // Toggle type pill filter
    await tester.ensureVisible(find.text('รายจ่าย').first);
    await tester.tap(find.text('รายจ่าย').first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('อาหารกลางวัน'), findsOneWidget);

    await tester.ensureVisible(find.text('ทั้งหมด').first);
    await tester.tap(find.text('ทั้งหมด').first);
    await tester.pumpAndSettle();

    // Expand search bar cleanly
    await tester.tap(find.byIcon(Icons.search_rounded));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Tab 2: Accounts (must NOT show nested "บัญชีทั้งหมด" AppBar)
    await tester.tap(find.text('บัญชี'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('บัญชีทั้งหมด'), findsNothing);
    expect(find.text('เพิ่มบัญชี'), findsOneWidget);
    expect(find.text('บัญชีหลัก SCB'), findsOneWidget);

    final accountsScroll = find.byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    ).first;
    await tester.scrollUntilVisible(find.text('KBank Platinum'), 200, scrollable: accountsScroll);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('KBank Platinum'), findsOneWidget);
    expect(find.byIcon(Icons.more_vert), findsWidgets);

    // Tab 3: Budget (Monthly + Special Projects)
    await tester.tap(find.text('งบประมาณ'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('อาหาร'), findsOneWidget);
    expect(find.text('แตะหมวดเพื่อดูรายการ'), findsNothing);
    expect(find.byTooltip('จัดการหมวดหมู่'), findsOneWidget);

    await tester.tap(find.text('โครงการพิเศษ'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('ทริปญี่ปุ่น'), findsOneWidget);
  }

  group('MoneyScreen Compact Minimal Flat UI Tests across 4 themes & PC/Mobile', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    final matrix = [
      (label: 'VAULT Light Mobile (390x844)', size: const Size(390, 844), theme: VaultTheme.lightTheme),
      (label: 'VAULT Dark PC (1280x900)', size: const Size(1280, 900), theme: VaultTheme.darkTheme),
      (label: 'Lumi Light Mobile (390x844)', size: const Size(390, 844), theme: LumiTheme.lightTheme),
      (label: 'Lumi Dark PC (1280x900)', size: const Size(1280, 900), theme: LumiTheme.darkTheme),
    ];

    for (final cfg in matrix) {
      testWidgets('renders all 3 tabs cleanly without overflow in ${cfg.label}', (tester) async {
        tester.view.physicalSize = cfg.size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final db = await createSeededMoneyDb();
        await tester.pumpWidget(buildMoneyTestApp(db, cfg.theme));
        await tester.pumpAndSettle();

        await verifyAllThreeTabs(tester);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await db.close();
      });
    }
  });
}
