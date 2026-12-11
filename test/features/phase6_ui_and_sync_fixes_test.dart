import 'package:drift/drift.dart' hide isNotNull, isNull, Column;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';
import 'package:myfinance/core/database/database_provider.dart';
import 'package:myfinance/core/theme/app_theme_style.dart';
import 'package:myfinance/core/theme/lumi_theme.dart';
import 'package:myfinance/core/theme/vault_theme.dart';
import 'package:myfinance/features/budget/presentation/budget_screen.dart';
import 'package:myfinance/features/categories/presentation/category_form_dialog.dart';
import 'package:myfinance/features/home/presentation/widgets/lumi/budget_hero_card.dart';
import 'package:myfinance/features/transactions/presentation/quick_add_screen.dart';
import 'package:myfinance/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('th', null);
    await initializeDateFormatting('th_TH', null);
    await initializeDateFormatting('en_US', null);
  });

  Future<AppDatabase> createSeededDb() async {
    final db = AppDatabase.forTesting(inMemoryConnection());
    final now = DateTime.now();
    final seedDate = DateTime(now.year, now.month, 10, 10, 0);

    await db.into(db.accounts).insert(
          AccountsCompanion.insert(
            id: 'acc-thb-1',
            name: 'SCB Saving',
            accountType: 'bank',
            currencyCode: 'THB',
            isDomestic: true,
            isDefault: const Value(true),
            createdAt: seedDate,
            updatedAt: seedDate,
          ),
        );
    await db.into(db.accounts).insert(
          AccountsCompanion.insert(
            id: 'acc-thb-2',
            name: 'KBANK Saving',
            accountType: 'bank',
            currencyCode: 'THB',
            isDomestic: true,
            createdAt: seedDate,
            updatedAt: seedDate,
          ),
        );
    await db.into(db.categories).insert(
          CategoriesCompanion.insert(
            id: 'cat-food',
            nameTh: 'อาหารและเครื่องดื่ม',
            nameEn: 'Food & Drink',
            categoryType: 'expense',
            isSystem: const Value(true),
            createdAt: seedDate,
            updatedAt: seedDate,
          ),
        );
    await db.into(db.categories).insert(
          CategoriesCompanion.insert(
            id: 'cat-rent',
            nameTh: 'ค่าเช่าบ้าน',
            nameEn: 'Rent',
            categoryType: 'expense',
            excludeFromBudget: const Value(true),
            createdAt: seedDate,
            updatedAt: seedDate,
          ),
        );
    await db.into(db.budgets).insert(
          BudgetsCompanion.insert(
            id: 'b-food',
            categoryId: 'cat-food',
            limitSatang: 1000000,
            createdAt: seedDate,
            updatedAt: seedDate,
          ),
        );
    await db.into(db.projects).insert(
          ProjectsCompanion.insert(
            id: 'proj-japan',
            name: 'Japan Trip',
            targetBudgetSatang: 5000000,
            startDate: seedDate,
            endDate: seedDate.add(const Duration(days: 7)),
            createdAt: seedDate,
            updatedAt: seedDate,
          ),
        );
    return db;
  }

  Widget buildTestApp({
    required AppDatabase db,
    required Widget child,
    required AppThemeStyle style,
    required Brightness brightness,
  }) {
    final themeData = style == AppThemeStyle.lumi
        ? (brightness == Brightness.dark
            ? LumiTheme.darkTheme
            : LumiTheme.lightTheme)
        : (brightness == Brightness.dark
            ? VaultTheme.darkTheme
            : VaultTheme.lightTheme);

    return ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
      ],
      child: MaterialApp(
        locale: const Locale('th'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: themeData,
        home: child,
      ),
    );
  }

  final modes = <(String, AppThemeStyle, Brightness)>[
    ('VAULT Light', AppThemeStyle.vault, Brightness.light),
    ('VAULT Dark', AppThemeStyle.vault, Brightness.dark),
    ('Lumi Light', AppThemeStyle.lumi, Brightness.light),
    ('Lumi Dark', AppThemeStyle.lumi, Brightness.dark),
  ];

  final viewports = <(String, Size)>[
    ('Mobile 390x844', const Size(390, 844)),
    ('PC 1280x900', const Size(1280, 900)),
  ];

  group('Phase 6 UI Fixes — Transfer Blue, Equal Switcher, Compact Fix Cost, Lumi Overlap', () {
    testWidgets(
        'BudgetScreen mode switcher maintains exact same width across Monthly Budget & Projects tabs and has no top Fix Cost button',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      final db = await createSeededDb();
      addTearDown(() => db.close());

      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        buildTestApp(
          db: db,
          style: AppThemeStyle.lumi,
          brightness: Brightness.light,
          child: const BudgetScreen(),
        ),
      );
      await tester.pumpAndSettle();

      final switcherFinder = find.byKey(const Key('budget_mode_switcher'));
      expect(switcherFinder, findsOneWidget);
      final sizeOnMonthly = tester.getSize(switcherFinder);

      // No Fix Cost exclusion button in top bar, and no 'แตะหมวดเพื่อดูรายการ' hint
      expect(find.byTooltip('หมวดที่ละเว้น'), findsNothing);
      expect(find.text('แตะหมวดเพื่อดูรายการ'), findsNothing);
      expect(find.byTooltip('จัดการหมวดหมู่'), findsOneWidget);

      // Switch to Special Projects tab -> no loading spinner flash
      await tester.tap(find.text('โครงการพิเศษ'));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await tester.pumpAndSettle();

      final sizeOnProjects = tester.getSize(switcherFinder);
      expect(sizeOnProjects.width, closeTo(sizeOnMonthly.width, 0.01));
      expect(sizeOnProjects.height, closeTo(sizeOnMonthly.height, 0.01));

      // Switch back to Monthly Budget tab -> zero flash / zero spinner
      await tester.tap(find.text('งบประมาณรายเดือน'));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });

    for (final (modeLabel, style, brightness) in modes) {
      for (final (sizeLabel, size) in viewports) {
        testWidgets('QuickAddScreen Transfer Blue renders cleanly on $modeLabel ($sizeLabel)',
            (tester) async {
          SharedPreferences.setMockInitialValues({});
          FlutterSecureStorage.setMockInitialValues({});
          final db = await createSeededDb();
          addTearDown(() => db.close());

          await tester.binding.setSurfaceSize(size);
          addTearDown(() => tester.binding.setSurfaceSize(null));

          await tester.pumpWidget(
            buildTestApp(
              db: db,
              style: style,
              brightness: brightness,
              child: const QuickAddScreen(initialType: 'transfer'),
            ),
          );
          await tester.pumpAndSettle();

          final ctx = tester.element(find.byType(QuickAddScreen));
          expect(
            VaultTheme.transferColor(ctx),
            brightness == Brightness.dark
                ? const Color(0xFF60A5FA)
                : const Color(0xFF2563EB),
          );
          expect(find.byIcon(Icons.arrow_forward_rounded), findsOneWidget);
          expect(tester.takeException(), isNull);
        });

        testWidgets('BudgetHeroCard Fix Cost pill renders cleanly on $modeLabel ($sizeLabel)',
            (tester) async {
          SharedPreferences.setMockInitialValues({});
          FlutterSecureStorage.setMockInitialValues({});
          final db = await createSeededDb();
          addTearDown(() => db.close());

          await tester.binding.setSurfaceSize(size);
          addTearDown(() => tester.binding.setSurfaceSize(null));

          await tester.pumpWidget(
            buildTestApp(
              db: db,
              style: style,
              brightness: brightness,
              child: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: 360,
                    child: BudgetHeroCard(
                      remainingSatang: 850000,
                      totalBudgetSatang: 1000000,
                      totalExpenseSatang: 150000,
                      excludedExpenseSatang: 420000,
                      onTap: () {},
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('lumi_hero_excluded_pill')), findsOneWidget);
          expect(tester.takeException(), isNull);
        });

        testWidgets('CategoryFormDialog compact Fix Cost toggle works on $modeLabel ($sizeLabel)',
            (tester) async {
          SharedPreferences.setMockInitialValues({});
          FlutterSecureStorage.setMockInitialValues({});
          final db = await createSeededDb();
          addTearDown(() => db.close());

          await tester.binding.setSurfaceSize(size);
          addTearDown(() => tester.binding.setSurfaceSize(null));

          await tester.pumpWidget(
            buildTestApp(
              db: db,
              style: style,
              brightness: brightness,
              child: const Scaffold(
                body: Center(
                  child: CategoryFormDialog(initialType: 'expense'),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('category_fix_cost_toggle_row')), findsOneWidget);
          await tester.tap(find.byKey(const Key('category_fix_cost_toggle_row')));
          await tester.pumpAndSettle();
          final sw = tester.widget<Switch>(find.byKey(const Key('category_fix_cost_switch')));
          expect(sw.value, isTrue);
          expect(tester.takeException(), isNull);
        });

        testWidgets('BudgetScreen renders cleanly on $modeLabel ($sizeLabel)',
            (tester) async {
          SharedPreferences.setMockInitialValues({});
          FlutterSecureStorage.setMockInitialValues({});
          final db = await createSeededDb();
          addTearDown(() => db.close());

          await tester.binding.setSurfaceSize(size);
          addTearDown(() => tester.binding.setSurfaceSize(null));

          await tester.pumpWidget(
            buildTestApp(
              db: db,
              style: style,
              brightness: brightness,
              child: const BudgetScreen(),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.byKey(const Key('budget_mode_switcher')), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
