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
import 'package:myfinance/features/financial_health/presentation/financial_health_screen.dart';
import 'package:myfinance/features/settings/presentation/trash_bin_screen.dart';
import 'package:myfinance/features/tax/presentation/tax_screen.dart';
import 'package:myfinance/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('th', null);
    await initializeDateFormatting('th_TH', null);
    await initializeDateFormatting('en_US', null);
  });

  Future<AppDatabase> createSeededPhase2Db() async {
    final db = AppDatabase.forTesting(inMemoryConnection());
    final now = DateTime.now();
    final txDate = DateTime(now.year, 6, 15, 10, 0);

    await db.into(db.accounts).insert(
          AccountsCompanion.insert(
            id: 'acc-active',
            name: 'SCB Saving',
            accountType: 'bank',
            currencyCode: 'THB',
            isDomestic: true,
            isDefault: const Value(true),
            createdAt: txDate,
            updatedAt: txDate,
          ),
        );

    await db.into(db.accounts).insert(
          AccountsCompanion.insert(
            id: 'acc-deleted',
            name: 'Old Closed Bank',
            accountType: 'bank',
            currencyCode: 'THB',
            isDomestic: true,
            createdAt: txDate,
            updatedAt: txDate,
            deletedAt: Value(now.subtract(const Duration(days: 3))),
          ),
        );

    await db.into(db.categories).insert(
          CategoriesCompanion.insert(
            id: 'cat-salary',
            nameTh: 'เงินเดือน',
            nameEn: 'Salary',
            categoryType: 'income',
            isSystem: const Value(true),
            createdAt: txDate,
            updatedAt: txDate,
          ),
        );

    await db.into(db.categories).insert(
          CategoriesCompanion.insert(
            id: 'cat-food',
            nameTh: 'อาหาร',
            nameEn: 'Food',
            categoryType: 'expense',
            isSystem: const Value(true),
            createdAt: txDate,
            updatedAt: txDate,
          ),
        );

    await db.into(db.budgets).insert(
          BudgetsCompanion.insert(
            id: 'budget-food',
            categoryId: 'cat-food',
            limitSatang: 1500000,
            isActive: const Value(true),
            createdAt: txDate,
            updatedAt: txDate,
          ),
        );

    await db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            id: 'tx-income-1',
            transactionType: 'income',
            amountOriginalSatang: 10000000,
            currencyCode: 'THB',
            amountThbSatang: 10000000,
            sourceAccountId: const Value('acc-active'),
            categoryId: const Value('cat-salary'),
            taxCategory: const Value('40_1'),
            withholdingTaxSatang: const Value(250000),
            transactionDate: txDate,
            note: const Value('เงินเดือนประจำเดือน'),
            createdAt: txDate,
            updatedAt: txDate,
          ),
        );

    await db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            id: 'tx-expense-1',
            transactionType: 'expense',
            amountOriginalSatang: 450000,
            currencyCode: 'THB',
            amountThbSatang: 450000,
            sourceAccountId: const Value('acc-active'),
            categoryId: const Value('cat-food'),
            transactionDate: now.subtract(const Duration(days: 1)),
            note: const Value('ค่าอาหารสัปดาห์นี้'),
            createdAt: txDate,
            updatedAt: txDate,
          ),
        );

    await db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            id: 'tx-deleted-1',
            transactionType: 'expense',
            amountOriginalSatang: 35000,
            currencyCode: 'THB',
            amountThbSatang: 35000,
            sourceAccountId: const Value('acc-active'),
            categoryId: const Value('cat-food'),
            transactionDate: now.subtract(const Duration(days: 2)),
            note: const Value('กาแฟที่ลบแล้ว'),
            createdAt: txDate,
            updatedAt: txDate,
            deletedAt: Value(now.subtract(const Duration(days: 2))),
          ),
        );

    await db.into(db.assets).insert(
          AssetsCompanion.insert(
            id: 'asset-deleted-1',
            symbol: 'AOT',
            name: 'Airports of Thailand',
            assetType: 'thai_stock',
            currencyCode: 'THB',
            defaultAccountId: 'acc-active',
            createdAt: txDate,
            updatedAt: txDate,
            deletedAt: Value(now.subtract(const Duration(days: 4))),
          ),
        );

    return db;
  }

  Widget buildApp(AppDatabase db, ThemeData theme, Widget home) {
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
        home: home,
      ),
    );
  }

  group('Phase 2 Settings Screens (Tax, Financial Health, Trash Bin) across 4 themes & PC/Mobile', () {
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
      testWidgets('renders Tax, FinancialHealth & TrashBin cleanly without overflow in ${cfg.label}', (tester) async {
        tester.view.physicalSize = cfg.size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final db = await createSeededPhase2Db();
        final currentYear = DateTime.now().year;
        final currentBeYear = currentYear + 543;

        // 1. TaxScreen + TaxRulesEditDialog
        await tester.pumpWidget(buildApp(db, cfg.theme, const TaxScreen()));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('ค.ศ. $currentYear (พ.ศ. $currentBeYear)'), findsOneWidget);
        expect(find.text('สรุปรายการภาษี ภ.ง.ด.'), findsOneWidget);

        await tester.tap(find.byIcon(Icons.tune_rounded));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('แก้ไขกฎและเพดานลดหย่อน'), findsOneWidget);
        expect(
          tester.renderObject<RenderParagraph>(find.text('บันทึกกฎภาษี')).didExceedMaxLines,
          isFalse,
        );
        if (cfg.isMobile) {
          expect(find.byType(BottomSheet), findsOneWidget);
        } else {
          expect(find.byType(Dialog), findsOneWidget);
        }
        await tester.tap(find.text('ยกเลิก'));
        await tester.pumpAndSettle();

        // 2. FinancialHealthScreen + MetricDetailSheet + HealthSettingsDialog
        await tester.pumpWidget(buildApp(db, cfg.theme, const FinancialHealthScreen()));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('คะแนนสุขภาพการเงินรวม'), findsOneWidget);
        expect(find.text('ตัวชี้วัด 8 ด้าน (Financial Metrics)'), findsOneWidget);

        final firstMetricChevron = find.byIcon(Icons.chevron_right_rounded).first;
        await tester.ensureVisible(firstMetricChevron);
        await tester.tap(firstMetricChevron);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('สูตรการคำนวณ'), findsOneWidget);
        await tester.tap(find.text('ปิดหน้าต่างนี้'));
        await tester.pumpAndSettle();

        await tester.tap(find.byIcon(Icons.tune_rounded));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('ตั้งค่าเกณฑ์สุขภาพการเงิน'), findsOneWidget);
        expect(
          tester.renderObject<RenderParagraph>(find.text('บันทึกการตั้งค่า')).didExceedMaxLines,
          isFalse,
        );
        await tester.tap(find.text('ยกเลิก'));
        await tester.pumpAndSettle();

        // 3. TrashBinScreen (Transactions, Accounts, Assets)
        await tester.pumpWidget(buildApp(db, cfg.theme, const TrashBinScreen()));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('กาแฟที่ลบแล้ว'), findsOneWidget);

        await tester.tap(find.text('บัญชี'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Old Closed Bank'), findsOneWidget);

        await tester.tap(find.text('หุ้น / สินทรัพย์'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('AOT'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await db.close();
      });
    }
  });
}
