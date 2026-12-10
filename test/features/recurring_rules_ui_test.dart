import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';
import 'package:myfinance/core/database/database_provider.dart';
import 'package:myfinance/core/theme/lumi_theme.dart';
import 'package:myfinance/core/theme/vault_theme.dart';
import 'package:myfinance/features/recurring/presentation/recurring_rule_dialog.dart';
import 'package:myfinance/features/recurring/presentation/recurring_rules_screen.dart';
import 'package:myfinance/l10n/app_localizations.dart';

void main() {
  Future<AppDatabase> createSeededDb() async {
    final db = AppDatabase.forTesting(inMemoryConnection());
    final accs = await db.accountsDao.getActiveAccounts();
    final accId = accs.first.id;
    final now = DateTime.now();

    await db.recurringTransactionsDao.createRule(
      RecurringRulesCompanion.insert(
        id: 'rule-coway',
        title: 'Coway - ตัดบัตรเครดิต',
        transactionType: 'expense',
        sourceAccountId: accId,
        amountSatang: 49000,
        currencyCode: 'THB',
        frequency: 'monthly',
        dayOfMonth: const Value(5),
        nextRunDate: DateTime(now.year, now.month, now.day).add(const Duration(days: 2)),
        autoPost: const Value(true),
        isActive: const Value(true),
        note: const Value('เครื่องกรองน้ำ [dom:5]'),
        createdAt: now,
        updatedAt: now,
      ),
    );

    await db.recurringTransactionsDao.createRule(
      RecurringRulesCompanion.insert(
        id: 'rule-salary',
        title: 'เงินเดือนประจำ',
        transactionType: 'income',
        sourceAccountId: accId,
        amountSatang: 5500000,
        currencyCode: 'THB',
        frequency: 'monthly',
        dayOfMonth: const Value(25),
        nextRunDate: DateTime(now.year, now.month, now.day).add(const Duration(days: 5)),
        autoPost: const Value(false),
        isActive: const Value(true),
        note: const Value('โบนัสและเงินเดือน [dom:25] [work_period:prev_month]'),
        createdAt: now,
        updatedAt: now,
      ),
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
        home: const RecurringRulesScreen(),
      ),
    );
  }

  group('RecurringRulesScreen Responsive & Theme Tests', () {
    final configs = [
      ('VAULT Light Mobile', VaultTheme.lightTheme, const Size(390, 844), const Locale('th')),
      ('VAULT Dark Mobile', VaultTheme.darkTheme, const Size(390, 844), const Locale('th')),
      ('Lumi Light Mobile', LumiTheme.lightTheme, const Size(390, 844), const Locale('th')),
      ('Lumi Dark Desktop', LumiTheme.darkTheme, const Size(1280, 900), const Locale('en')),
    ];

    for (final cfg in configs) {
      testWidgets('renders compact Minimal Flat List & Forecast tab cleanly (${cfg.$1})', (tester) async {
        tester.view.physicalSize = cfg.$3;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final db = await createSeededDb();
        addTearDown(() async => await db.close());

        await tester.pumpWidget(buildHarness(db: db, theme: cfg.$2, locale: cfg.$4));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Coway - ตัดบัตรเครดิต'), findsOneWidget);
        expect(find.text('เงินเดือนประจำ'), findsOneWidget);
        expect(
          tester.getSize(find.text('Coway - ตัดบัตรเครดิต')).width,
          greaterThan(180),
        );
        final compactScheduleFinder = cfg.$4.languageCode == 'th'
            ? find.textContaining('ทุกวันที่ 5 •')
            : find.textContaining('Every day 5 •');
        expect(compactScheduleFinder, findsOneWidget);
        expect(
          tester.getSize(compactScheduleFinder).width,
          greaterThan(110),
        );

        // No heavy Card widgets in the list
        expect(find.byType(Card), findsNothing);

        // Switch to 30-Day Forecast tab
        final forecastTabText = cfg.$4.languageCode == 'th' ? 'พยากรณ์ 30 วัน' : '30-Day Forecast';
        await tester.tap(find.text(forecastTabText));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Coway - ตัดบัตรเครดิต'), findsOneWidget);
      });
    }
  });

  group('RecurringRulesScreen Filtering & Adaptive Modal Create/Edit Tests', () {
    testWidgets('filters by type and opens BottomSheet on mobile to create rule with Money satang precision', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final db = await createSeededDb();
      addTearDown(() async => await db.close());

      await tester.pumpWidget(buildHarness(db: db, theme: LumiTheme.lightTheme));
      await tester.pumpAndSettle();

      // Filter by Expense only
      await tester.tap(find.byKey(const Key('recurring_filter_expense')));
      await tester.pumpAndSettle();
      expect(find.text('Coway - ตัดบัตรเครดิต'), findsOneWidget);
      expect(find.text('เงินเดือนประจำ'), findsNothing);

      // Reset to All
      await tester.tap(find.byKey(const Key('recurring_filter_all')));
      await tester.pumpAndSettle();

      // Open Create Rule BottomSheet
      await tester.tap(find.byKey(const Key('recurring_fab_create')));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(RecurringRuleDialog), findsOneWidget);

      // Select Income type -> reveals accrued/tax section
      await tester.tap(find.byKey(const Key('recurring_form_type_income')));
      await tester.pumpAndSettle();
      expect(find.text('ตั้งค่ารายรับค้างรับ & ภาษี'), findsOneWidget);

      // Switch back to Expense and fill form
      await tester.tap(find.byKey(const Key('recurring_form_type_expense')));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('recurring_form_title_field')), 'YouTube Premium');
      await tester.enterText(find.byKey(const Key('recurring_form_amount_field')), '159.50');
      await tester.tap(find.byKey(const Key('recurring_form_freq_monthly')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('recurring_form_dom_field')), '18');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('recurring_form_save_btn')));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('YouTube Premium'), findsOneWidget);

      // Verify exact satang saved in DB (159.50 THB = 15950 satang)
      final allRules = await db.recurringTransactionsDao.getAllRules();
      final yt = allRules.firstWhere((r) => r.title == 'YouTube Premium');
      expect(yt.amountSatang, equals(15950));
      expect(yt.dayOfMonth, equals(18));
      expect(yt.note, contains('[dom:18]'));
    });

    testWidgets('opens centered Dialog on desktop and strips internal tags in Note field when editing', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final db = await createSeededDb();
      addTearDown(() async => await db.close());

      await tester.pumpWidget(buildHarness(db: db, theme: VaultTheme.darkTheme));
      await tester.pumpAndSettle();

      // Tap existing income rule to edit
      await tester.tap(find.text('เงินเดือนประจำ'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(Dialog), findsOneWidget);

      // Note field should show clean user text without [dom:25] or [work_period:prev_month]
      final noteField = tester.widget<TextFormField>(find.byKey(const Key('recurring_form_note_field')));
      expect(noteField.controller?.text, equals('โบนัสและเงินเดือน'));

      // Save without changing -> internal tags preserved cleanly
      await tester.tap(find.byKey(const Key('recurring_form_save_btn')));
      await tester.pumpAndSettle();

      final rules = await db.recurringTransactionsDao.getAllRules();
      final edited = rules.firstWhere((r) => r.id == 'rule-salary');
      expect(edited.note, contains('[dom:25]'));
      expect(edited.note, contains('[work_period:prev_month]'));
      expect(tester.takeException(), isNull);
    });
  });
}
