import 'package:drift/drift.dart' hide isNotNull, isNull, Column;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';
import 'package:myfinance/core/database/database_provider.dart';
import 'package:myfinance/core/theme/lumi_theme.dart';
import 'package:myfinance/core/theme/vault_theme.dart';
import 'package:myfinance/features/accounts/presentation/add_account_dialog.dart';
import 'package:myfinance/features/accounts/presentation/edit_credit_card_dialog.dart';
import 'package:myfinance/features/budget/presentation/budget_screen.dart';
import 'package:myfinance/features/categories/presentation/category_form_dialog.dart';
import 'package:myfinance/features/transactions/presentation/edit_transaction_dialog.dart';
import 'package:myfinance/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('th', null);
    await initializeDateFormatting('th_TH', null);
    await initializeDateFormatting('en_US', null);
  });

  Future<({AppDatabase db, Account creditCard, Category category, Transaction tx})> createSeededModalDb() async {
    final db = AppDatabase.forTesting(inMemoryConnection());
    final now = DateTime(2026, 12, 4, 14, 30);

    await db.into(db.accounts).insert(
          AccountsCompanion.insert(
            id: 'acc-scb',
            name: 'SCB Main',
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
            id: 'acc-kbank-cc',
            name: 'KBank Platinum',
            accountType: 'credit_card',
            currencyCode: 'THB',
            isDomestic: true,
            closingDay: const Value(20),
            dueDay: const Value(5),
            creditLimitSatang: const Value(10000000),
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
            isSystem: const Value(true),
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
            isSystem: const Value(true),
            createdAt: now,
            updatedAt: now,
          ),
        );

    await db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            id: 'tx-accrued-1',
            transactionType: 'income',
            amountOriginalSatang: 3500000,
            currencyCode: 'THB',
            amountThbSatang: 3500000,
            sourceAccountId: const Value('acc-scb'),
            categoryId: const Value('cat-salary'),
            workPeriod: const Value('2026-11'),
            isCleared: const Value(false),
            taxCategory: const Value('40_1'),
            transactionDate: now,
            note: const Value('ค่าเวรเดือนพฤศจิกายน'),
            createdAt: now,
            updatedAt: now,
          ),
        );

    final cc = await (db.select(db.accounts)..where((a) => a.id.equals('acc-kbank-cc'))).getSingle();
    final cat = await (db.select(db.categories)..where((c) => c.id.equals('cat-food'))).getSingle();
    final tx = await (db.select(db.transactions)..where((t) => t.id.equals('tx-accrued-1'))).getSingle();

    return (db: db, creditCard: cc, category: cat, tx: tx);
  }

  Widget buildHarness(AppDatabase db, ThemeData theme, Widget child) {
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
        home: child,
      ),
    );
  }

  group('Phase 1 Adaptive Form Modals across 4 themes & PC/Mobile', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    final matrix = [
      (label: 'VAULT Light Mobile (390x844)', size: const Size(390, 844), theme: VaultTheme.lightTheme, isMobile: true),
      (label: 'VAULT Dark PC (1280x900)', size: const Size(1280, 900), theme: VaultTheme.darkTheme, isMobile: false),
      (label: 'Lumi Light Mobile (390x844)', size: const Size(390, 844), theme: LumiTheme.lightTheme, isMobile: true),
      (label: 'Lumi Dark PC (1280x900)', size: const Size(1280, 900), theme: LumiTheme.darkTheme, isMobile: false),
    ];

    for (final cfg in matrix) {
      testWidgets('renders all Phase 1 Add/Edit modals without overflow in ${cfg.label}', (tester) async {
        tester.view.physicalSize = cfg.size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final seeded = await createSeededModalDb();
        late BuildContext hostCtx;

        await tester.pumpWidget(
          buildHarness(
            seeded.db,
            cfg.theme,
            Scaffold(
              body: Builder(
                builder: (ctx) {
                  hostCtx = ctx;
                  return const Center(child: Text('Host'));
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. AddAccountDialog
        AddAccountDialog.show(hostCtx);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('เพิ่มบัญชีใหม่'), findsOneWidget);
        expect(find.text('สร้างบัญชี'), findsOneWidget);
        if (cfg.isMobile) {
          expect(find.byType(BottomSheet), findsOneWidget);
        } else {
          expect(find.byType(Dialog), findsOneWidget);
        }
        await tester.tap(find.text('ยกเลิก'));
        await tester.pumpAndSettle();

        // 2. EditCreditCardDialog
        EditCreditCardDialog.show(hostCtx, account: seeded.creditCard);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('แก้ไขข้อมูลบัตรเครดิต'), findsOneWidget);
        await tester.tap(find.text('ยกเลิก'));
        await tester.pumpAndSettle();

        // 3. CategoryFormDialog
        CategoryFormDialog.show(hostCtx, category: seeded.category);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('แก้ไขหมวดหมู่'), findsOneWidget);
        expect(find.text('บันทึกการแก้ไข'), findsOneWidget);
        expect(
          tester.renderObject<RenderParagraph>(find.text('บันทึกการแก้ไข')).didExceedMaxLines,
          isFalse,
        );
        await tester.tap(find.text('ยกเลิก'));
        await tester.pumpAndSettle();

        // 4. EditTransactionDialog (Accrued income + workPeriod + tax category)
        EditTransactionDialog.show(hostCtx, seeded.tx);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('แก้ไขรายการ'), findsOneWidget);
        expect(find.text('บันทึกการแก้ไข'), findsOneWidget);
        expect(
          tester.renderObject<RenderParagraph>(find.text('บันทึกการแก้ไข')).didExceedMaxLines,
          isFalse,
        );
        await tester.tap(find.text('ยกเลิก'));
        await tester.pumpAndSettle();

        // 5. BudgetScreen Add Budget & New Special Project modals
        await tester.pumpWidget(
          buildHarness(
            seeded.db,
            cfg.theme,
            const BudgetScreen(),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('ตั้งงบประมาณหมวดหมู่'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('ตั้งงบประมาณรายเดือน'), findsOneWidget);
        await tester.tap(find.text('ยกเลิก'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('โครงการพิเศษ'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('สร้างโครงการใหม่'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('สร้างโครงการพิเศษใหม่'), findsOneWidget);
        await tester.tap(find.text('ยกเลิก'));
        await tester.pumpAndSettle();

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await seeded.db.close();
      });
    }
  });
}
