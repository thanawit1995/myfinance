import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';
import 'package:myfinance/core/database/database_provider.dart';
import 'package:myfinance/core/theme/lumi_theme.dart';
import 'package:myfinance/core/theme/vault_theme.dart';
import 'package:myfinance/features/summary/presentation/monthly_summary_screen.dart';
import 'package:myfinance/features/summary/presentation/period_comparison_screen.dart';
import 'package:myfinance/features/summary/presentation/widgets/period_comparison_panel.dart';
import 'package:myfinance/l10n/app_localizations.dart';

void main() {
  Future<AppDatabase> createSeededDb() async {
    final db = AppDatabase.forTesting(inMemoryConnection());
    final accs = await db.accountsDao.getActiveAccounts();
    final accId = accs.first.id;

    Future<void> addTx(
      String id,
      String type,
      int satang,
      DateTime date, {
      String? catId,
      String? tag,
    }) async {
      await db.transactionsDao.insertTransaction(
        TransactionsCompanion.insert(
          id: id,
          transactionType: type,
          sourceAccountId: Value(accId),
          categoryId: Value(catId),
          tag: Value(tag),
          amountOriginalSatang: satang,
          currencyCode: 'THB',
          amountThbSatang: satang,
          transactionDate: date,
          createdAt: date,
          updatedAt: date,
        ),
      );
    }

    // Seed Oct & Nov 2026
    await addTx(
      't-oct-inc',
      'income',
      6000000,
      DateTime(2026, 10, 25),
      catId: 'cat-inc-0000-4000-8000-000000000001',
    );
    await addTx(
      't-oct-exp',
      'expense',
      2500000,
      DateTime(2026, 10, 12),
      catId: 'cat-exp-0000-4000-8000-000000000001',
    );
    await addTx(
      't-nov-inc',
      'income',
      8000000,
      DateTime(2026, 11, 25),
      catId: 'cat-inc-0000-4000-8000-000000000001',
    );
    await addTx(
      't-nov-exp',
      'expense',
      3000000,
      DateTime(2026, 11, 10),
      catId: 'cat-exp-0000-4000-8000-000000000001',
    );
    await addTx(
      't-nov-inv',
      'invest_buy',
      1500000,
      DateTime(2026, 11, 14),
      tag: 'investment_buy:asset-1',
    );

    return db;
  }

  Widget buildHarness({
    required AppDatabase db,
    required ThemeData theme,
    Locale locale = const Locale('th'),
  }) {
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
        locale: locale,
        home: MonthlySummaryScreen(initialMonth: DateTime(2026, 11, 1)),
      ),
    );
  }

  group('MonthlySummaryScreen Responsive & Theme Tests', () {
    final configs = [
      ('VAULT Light Mobile', VaultTheme.lightTheme, const Size(390, 844), const Locale('th')),
      ('VAULT Dark Mobile', VaultTheme.darkTheme, const Size(390, 844), const Locale('th')),
      ('Lumi Light Mobile', LumiTheme.lightTheme, const Size(390, 844), const Locale('th')),
      ('Lumi Dark Desktop', LumiTheme.darkTheme, const Size(1280, 900), const Locale('en')),
    ];

    for (final cfg in configs) {
      testWidgets('renders cleanly with Donut chart & collapsed comparison (${cfg.$1})', (tester) async {
        tester.view.physicalSize = cfg.$3;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final db = await createSeededDb();
        addTearDown(() async => await db.close());

        await tester.pumpWidget(buildHarness(db: db, theme: cfg.$2, locale: cfg.$4));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(PieChart), findsOneWidget);
        expect(find.byType(PeriodComparisonPanel), findsNothing);
        expect(
          find.byKey(const Key('summary_appbar_networth_btn')),
          findsNothing,
        );
        expect(find.byIcon(Icons.refresh_rounded), findsNothing);
        expect(
          find.byKey(const Key('summary_appbar_calendar_btn')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('summary_appbar_compare_btn')),
          findsOneWidget,
        );

        final lineChart = tester.widget<LineChart>(find.byType(LineChart));
        expect(lineChart.duration, equals(Duration.zero));

        // Comparison table rows (Avg/Total) must be hidden initially
        expect(find.byKey(const Key('comparison_preset_last3')), findsNothing);
      });
    }
  });

  group('MonthlySummaryScreen Interactive Comparison & Controls', () {
    testWidgets(
      'opens comparison modal with vertical bar chart and budgeted-only toggle, switches presets, toggles Short/Full, and jumps period on row tap',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final db = await createSeededDb();
        addTearDown(() async => await db.close());

        await tester.pumpWidget(
          buildHarness(db: db, theme: LumiTheme.lightTheme),
        );
        await tester.pumpAndSettle();

        // Initially hidden
        expect(find.text('เฉลี่ย'), findsNothing);
        expect(find.byType(BarChart), findsNothing);

        // Open dedicated comparison screen from top AppBar bar chart button
        await tester.tap(find.byKey(const Key('summary_appbar_compare_btn')));
        await tester.pumpAndSettle();

        expect(find.byType(PeriodComparisonScreen), findsOneWidget);
        expect(find.byType(BarChart), findsOneWidget);
        expect(
          find.byKey(const Key('comparison_orientation_toggle')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('comparison_budgeted_only_toggle')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('comparison_preset_last3')), findsOneWidget);
        await tester.ensureVisible(find.text('เฉลี่ย'));
        expect(find.text('เฉลี่ย'), findsOneWidget);
        expect(find.text('รวม'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Toggle landscape view button on mobile
        await tester.tap(
          find.byKey(const Key('comparison_orientation_toggle')),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Toggle budgeted-only filter
        await tester.ensureVisible(
          find.byKey(const Key('comparison_budgeted_only_toggle')),
        );
        await tester.tap(
          find.byKey(const Key('comparison_budgeted_only_toggle')),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Toggle back to all expenses & income
        await tester.tap(
          find.byKey(const Key('comparison_budgeted_only_toggle')),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Switch to 12M preset to verify horizontally scrollable bar chart renders without crowding or overflow
        await tester.ensureVisible(
          find.byKey(const Key('comparison_preset_last12')),
        );
        await tester.tap(find.byKey(const Key('comparison_preset_last12')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Switch to 3M preset
        await tester.ensureVisible(
          find.byKey(const Key('comparison_preset_last3')),
        );
        await tester.tap(find.byKey(const Key('comparison_preset_last3')));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('ต.ค. 26').last);
        expect(find.text('ต.ค. 26'), findsWidgets);

        // Toggle Full number format
        await tester.ensureVisible(
          find.byKey(const Key('comparison_format_full')),
        );
        await tester.tap(find.byKey(const Key('comparison_format_full')));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('ตุลาคม 2026'));
        expect(find.text('ตุลาคม 2026'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Tap Oct 2026 row in table to return and jump to October 2026
        await tester.tap(find.text('ตุลาคม 2026'));
        await tester.pumpAndSettle();

        // Returned to MonthlySummaryScreen with header displaying ตุลาคม 2026
        expect(find.byType(PeriodComparisonScreen), findsNothing);
        expect(find.text('ตุลาคม 2026'), findsWidgets);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('switches category tab and accounting basis without errors', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final db = await createSeededDb();
      addTearDown(() async => await db.close());

      await tester.pumpWidget(buildHarness(db: db, theme: VaultTheme.darkTheme));
      await tester.pumpAndSettle();

      // Toggle to Income categories
      await tester.tap(find.text('รายรับ').last);
      await tester.pumpAndSettle();
      expect(find.text('รายรับแยกตามหมวดหมู่'), findsOneWidget);

      // Toggle Cash Basis
      await tester.tap(find.text('เงินเข้าจริง'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
