import 'package:drift/drift.dart' hide isNotNull, isNull, Column;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';
import 'package:myfinance/core/database/database_provider.dart';
import 'package:myfinance/core/sync/auth_service.dart'
    show AuthService, authServiceProvider, currentUserProvider;
import 'package:myfinance/core/theme/app_theme_style.dart';
import 'package:myfinance/core/theme/lumi_theme.dart';
import 'package:myfinance/core/theme/vault_theme.dart';
import 'package:myfinance/core/widgets/calculator_amount_bar.dart';
import 'package:myfinance/features/transactions/presentation/edit_transaction_dialog.dart';
import 'package:myfinance/features/transactions/presentation/quick_add_screen.dart';
import 'package:myfinance/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAuthService implements AuthService {
  @override
  bool get isLoggedIn => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting('th', null);
    await initializeDateFormatting('th_TH', null);
    await initializeDateFormatting('en_US', null);
  });

  Future<AppDatabase> createSeededDb() async {
    final db = AppDatabase.forTesting(inMemoryConnection());
    final seedDate = DateTime(2026, 12, 18, 10, 0);

    await db.into(db.accounts).insert(
          AccountsCompanion.insert(
            id: 'acc-thb',
            name: 'SCB Saving',
            accountType: 'bank',
            currencyCode: 'THB',
            isDomestic: true,
            isDefault: const Value(true),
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

    return db;
  }

  Widget wrapWithTheme({
    required Widget child,
    required AppThemeStyle style,
    required ThemeMode mode,
    Locale locale = const Locale('th'),
  }) {
    final lightTheme =
        style == AppThemeStyle.lumi ? LumiTheme.lightTheme : VaultTheme.lightTheme;
    final darkTheme =
        style == AppThemeStyle.lumi ? LumiTheme.darkTheme : VaultTheme.darkTheme;

    return MaterialApp(
      locale: locale,
      supportedLocales: const [Locale('th'), Locale('en')],
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: lightTheme,
      darkTheme: darkTheme,
      themeMode: mode,
      home: child,
    );
  }

  group('CalculatorAmountBar widget tests', () {
    testWidgets('omits ÷2 and preview row so height never shifts during expression entry',
        (tester) async {
      final controller = TextEditingController(text: '840');
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        wrapWithTheme(
          style: AppThemeStyle.vault,
          mode: ThemeMode.light,
          child: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: CalculatorAmountBar(
                controller: controller,
                currencySymbol: '฿',
                isExpanded: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('÷2'), findsNothing);
      for (final op in ['+', '−', '×', '÷', '=']) {
        expect(find.text(op), findsOneWidget);
      }
      expect(find.byIcon(Icons.backspace_outlined), findsOneWidget);

      final heightBefore =
          tester.getSize(find.byType(CalculatorAmountBar)).height;

      await tester.tap(find.text('÷'));
      await tester.pumpAndSettle();
      expect(controller.text, '840÷');

      controller.text = '840÷2';
      await tester.pumpAndSettle();

      // No shifting preview banner
      expect(find.textContaining('ผลลัพธ์'), findsNothing);
      final heightAfter =
          tester.getSize(find.byType(CalculatorAmountBar)).height;
      expect(heightAfter, heightBefore);

      // Tap = -> applies "420"
      await tester.tap(find.text('='));
      await tester.pumpAndSettle();
      expect(controller.text, '420');

      // Backspace works cleanly
      await tester.tap(find.byIcon(Icons.backspace_outlined));
      await tester.pumpAndSettle();
      expect(controller.text, '42');
    });

    testWidgets('renders cleanly across all 4 color states and 2 screen sizes',
        (tester) async {
      final combos = [
        (AppThemeStyle.vault, ThemeMode.light),
        (AppThemeStyle.vault, ThemeMode.dark),
        (AppThemeStyle.lumi, ThemeMode.light),
        (AppThemeStyle.lumi, ThemeMode.dark),
      ];
      final sizes = [
        const Size(390, 844), // OPPO Find X9 mobile
        const Size(1280, 900), // Windows PC
      ];

      for (final size in sizes) {
        for (final (style, mode) in combos) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          final controller = TextEditingController(text: '1,250+350×2');
          await tester.pumpWidget(
            wrapWithTheme(
              style: style,
              mode: mode,
              child: Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(16),
                  child: CalculatorAmountBar(
                    controller: controller,
                    currencySymbol: '฿',
                    isExpanded: true,
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('÷2'), findsNothing);
          expect(find.text('='), findsOneWidget);
          expect(tester.takeException(), isNull);
          controller.dispose();
        }
      }
    });
  });

  group('QuickAddScreen & EditTransactionDialog inline calculator integration', () {
    testWidgets('QuickAddScreen toggles calculator and saves evaluated satang directly',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final db = await createSeededDb();
      addTearDown(db.close);

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            authServiceProvider.overrideWithValue(_FakeAuthService()),
            currentUserProvider.overrideWithValue(null),
          ],
          child: wrapWithTheme(
            style: AppThemeStyle.lumi,
            mode: ThemeMode.light,
            child: const QuickAddScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open calculator bar via toggle icon
      await tester.tap(find.byKey(const Key('quick_add_calc_toggle')));
      await tester.pumpAndSettle();
      expect(find.text('+'), findsOneWidget);
      expect(find.text('÷2'), findsNothing);

      // Enter 840+60 and verify bar evaluates directly on Save
      final amountField = find.byType(TextField).first;
      await tester.enterText(amountField, '840+60');
      await tester.pumpAndSettle();

      final saveBtn = find.text('บันทึกรายการ');
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      final saved = await db.select(db.transactions).get();
      expect(saved.length, 1);
      expect(saved.first.amountOriginalSatang, 90000);
      expect(saved.first.amountThbSatang, 90000);
      expect(tester.takeException(), isNull);
    });

    testWidgets('EditTransactionDialog supports inline calculator expression on edit',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final db = await createSeededDb();
      addTearDown(db.close);

      final now = DateTime(2026, 12, 18, 12, 0);
      await db.into(db.transactions).insert(
            TransactionsCompanion.insert(
              id: 'tx-edit-calc',
              transactionType: 'expense',
              sourceAccountId: const Value('acc-thb'),
              categoryId: const Value('cat-food'),
              amountOriginalSatang: 50000,
              currencyCode: 'THB',
              amountThbSatang: 50000,
              transactionDate: now,
              note: const Value('Dinner'),
              createdAt: now,
              updatedAt: now,
            ),
          );
      final tx = await (db.select(db.transactions)
            ..where((t) => t.id.equals('tx-edit-calc')))
          .getSingle();

      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            authServiceProvider.overrideWithValue(_FakeAuthService()),
            currentUserProvider.overrideWithValue(null),
          ],
          child: wrapWithTheme(
            style: AppThemeStyle.vault,
            mode: ThemeMode.dark,
            child: Scaffold(
              body: EditTransactionDialog(transaction: tx, isBottomSheet: true),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('edit_tx_calc_toggle')));
      await tester.pumpAndSettle();
      expect(find.text('÷2'), findsNothing);
      expect(find.text('÷'), findsOneWidget);

      await tester.tap(find.text('÷'));
      await tester.pumpAndSettle();

      final amountField = find.widgetWithText(TextFormField, '500÷');
      expect(amountField, findsOneWidget);
      await tester.enterText(amountField, '500÷2');
      await tester.pumpAndSettle();

      await tester.tap(find.text('='));
      await tester.pumpAndSettle();
      expect(find.text('250'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
