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
import 'package:myfinance/features/summary/presentation/spending_calendar_screen.dart';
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

  Future<AppDatabase> createSeededCalendarDb() async {
    final db = AppDatabase.forTesting(inMemoryConnection());
    final base = DateTime(2026, 11, 1);

    await db.into(db.accounts).insert(
          AccountsCompanion.insert(
            id: 'acc-1',
            name: 'SCB',
            accountType: 'bank',
            currencyCode: 'THB',
            isDomestic: true,
            createdAt: base,
            updatedAt: base,
          ),
        );

    await db.into(db.categories).insert(
          CategoriesCompanion.insert(
            id: 'cat-food',
            nameTh: 'อาหาร',
            nameEn: 'Food',
            categoryType: 'expense',
            createdAt: base,
            updatedAt: base,
          ),
        );

    await db.into(db.categories).insert(
          CategoriesCompanion.insert(
            id: 'cat-rent',
            nameTh: 'ค่าเช่าห้อง',
            nameEn: 'Rent',
            categoryType: 'expense',
            excludeFromBudget: const Value(true),
            createdAt: base,
            updatedAt: base,
          ),
        );

    // Day 5: lunch 450 THB
    await db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            id: 'tx-cal-1',
            transactionType: 'expense',
            sourceAccountId: const Value('acc-1'),
            categoryId: const Value('cat-food'),
            amountOriginalSatang: 45000,
            currencyCode: 'THB',
            amountThbSatang: 45000,
            transactionDate: DateTime(2026, 11, 5, 12, 30),
            note: const Value('Ramen Lunch'),
            createdAt: base,
            updatedAt: base,
          ),
        );

    // Day 10: rent (Fix Cost) 12,000 THB
    await db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            id: 'tx-cal-2',
            transactionType: 'expense',
            sourceAccountId: const Value('acc-1'),
            categoryId: const Value('cat-rent'),
            amountOriginalSatang: 1200000,
            currencyCode: 'THB',
            amountThbSatang: 1200000,
            transactionDate: DateTime(2026, 11, 10, 9, 0),
            note: const Value('Monthly Condo Rent'),
            createdAt: base,
            updatedAt: base,
          ),
        );

    return db;
  }

  Widget buildApp({
    required AppDatabase db,
    required AppThemeStyle style,
    required ThemeMode mode,
    DateTime? initialMonth,
  }) {
    final lightTheme =
        style == AppThemeStyle.lumi ? LumiTheme.lightTheme : VaultTheme.lightTheme;
    final darkTheme =
        style == AppThemeStyle.lumi ? LumiTheme.darkTheme : VaultTheme.darkTheme;

    return ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        authServiceProvider.overrideWithValue(_FakeAuthService()),
        currentUserProvider.overrideWithValue(null),
      ],
      child: MaterialApp(
        key: ValueKey('${style.name}_${mode.name}'),
        locale: const Locale('th'),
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
        home: SpendingCalendarScreen(
          initialMonth: initialMonth ?? DateTime(2026, 11, 1),
        ),
      ),
    );
  }

  group('SpendingCalendarScreen widget tests', () {
    testWidgets('renders cleanly across all 4 color states and mobile/desktop layouts',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final db = await createSeededCalendarDb();
      addTearDown(db.close);

      final combos = [
        (AppThemeStyle.vault, ThemeMode.light),
        (AppThemeStyle.vault, ThemeMode.dark),
        (AppThemeStyle.lumi, ThemeMode.light),
        (AppThemeStyle.lumi, ThemeMode.dark),
      ];
      final sizes = [
        const Size(390, 844), // OPPO Find X9 mobile
        const Size(1280, 900), // Windows PC 2-column
      ];

      for (final size in sizes) {
        for (final (style, mode) in combos) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          await tester.pumpWidget(buildApp(db: db, style: style, mode: mode));
          await tester.pumpAndSettle();

          expect(find.text('ปฏิทินรายจ่าย'), findsOneWidget);
          expect(find.textContaining('2026'), findsWidgets);
          expect(tester.takeException(), isNull);
        }
      }
    });

    testWidgets('selects days, shows transactions/no-spend badge, and filters Fix Cost',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final db = await createSeededCalendarDb();
      addTearDown(db.close);

      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        buildApp(
          db: db,
          style: AppThemeStyle.lumi,
          mode: ThemeMode.light,
          initialMonth: DateTime(2026, 11, 1),
        ),
      );
      await tester.pumpAndSettle();

      // Day 1 has no transactions -> No-Spend Day badge shown
      expect(find.text('วันไม่ใช้เงิน ✨'), findsOneWidget);

      // Tap day 5 -> shows Ramen Lunch
      await tester.tap(find.byKey(const Key('calendar_day_5')));
      await tester.pumpAndSettle();
      expect(find.text('Ramen Lunch'), findsOneWidget);

      // Tap day 10 -> shows Monthly Condo Rent
      await tester.tap(find.byKey(const Key('calendar_day_10')));
      await tester.pumpAndSettle();
      expect(find.text('Monthly Condo Rent'), findsOneWidget);

      // Toggle Fix Cost exclusion -> Monthly Condo Rent hidden and excluded note appears
      await tester.tap(find.byKey(const Key('spending_calendar_fix_cost_filter')));
      await tester.pumpAndSettle();
      expect(find.text('Monthly Condo Rent'), findsNothing);
      expect(find.textContaining('ซ่อน Fix Cost/โครงการ'), findsOneWidget);

      // Step to previous month -> October 2026
      await tester.tap(find.byKey(const Key('spending_calendar_prev_month')));
      await tester.pumpAndSettle();
      expect(find.textContaining('2026'), findsWidgets);
      expect(find.byKey(const Key('spending_calendar_today_btn')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
