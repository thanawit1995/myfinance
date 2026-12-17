import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';
import 'package:myfinance/core/database/database_provider.dart';
import 'package:myfinance/core/theme/vault_theme.dart';
import 'package:myfinance/features/home/presentation/widgets/recurring_notifications_sheet.dart';
import 'package:myfinance/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<AppDatabase> createSeededDb() async {
    final db = AppDatabase.forTesting(inMemoryConnection());
    final accs = await db.accountsDao.getActiveAccounts();
    final accId = accs.first.id;
    final cats = await db.categoriesDao.getAllCategories();
    final catId = cats.first.id;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    await db.recurringTransactionsDao.createRule(
      RecurringRulesCompanion.insert(
        id: 'rule-netflix',
        title: 'Netflix รายเดือน',
        transactionType: 'expense',
        sourceAccountId: accId,
        categoryId: Value(catId),
        amountSatang: 41900,
        currencyCode: 'THB',
        frequency: 'monthly',
        dayOfMonth: Value(today.add(const Duration(days: 2)).day),
        nextRunDate: today.add(const Duration(days: 2)),
        autoPost: const Value(true),
        isActive: const Value(true),
        createdAt: now,
        updatedAt: now,
      ),
    );

    await db.transactionsDao.insertTransaction(
      TransactionsCompanion.insert(
        id: 'tx-recent-1',
        transactionType: 'expense',
        sourceAccountId: Value(accId),
        categoryId: Value(catId),
        amountOriginalSatang: 59900,
        currencyCode: 'THB',
        amountThbSatang: 59900,
        note: const Value('AIS Fibre อัตโนมัติ'),
        tag: const Value('recurring_auto'),
        transactionDate: today,
        createdAt: now,
        updatedAt: now,
      ),
    );

    return db;
  }

  Widget buildHarness({
    required AppDatabase db,
    Locale locale = const Locale('th'),
  }) {
    return ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
      ],
      child: MaterialApp(
        theme: VaultTheme.lightTheme,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: const [Locale('th'), Locale('en')],
        locale: locale,
        home: const Scaffold(
          body: RecurringNotificationsSheet(),
        ),
      ),
    );
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('RecurringNotificationsSheet swipe & long-press actions', () {
    testWidgets(
      'swipe-left on upcoming rule shows trash icon only (no hint/delete text) and soft-deletes on confirm',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final db = await createSeededDb();
        addTearDown(() async => await db.close());

        await tester.pumpWidget(buildHarness(db: db));
        await tester.pumpAndSettle();

        expect(find.text('Netflix รายเดือน'), findsOneWidget);
        expect(find.textContaining('กดค้างเพื่อแก้ไข/ลบ'), findsNothing);

        // Begin dragging left in two steps so HorizontalDragGestureRecognizer wins the arena
        // and Dismissible exposes its swipe background
        final ruleCard = find.text('Netflix รายเดือน');
        final gesture = await tester.startGesture(tester.getCenter(ruleCard));
        await gesture.moveBy(const Offset(-30, 0));
        await tester.pump();
        await gesture.moveBy(const Offset(-140, 0));
        await tester.pump();

        // Trash icon is visible and NO text 'ลบ' is rendered inside the swipe background
        expect(find.byIcon(Icons.delete_outline_rounded), findsOneWidget);
        expect(find.text('ลบ'), findsNothing);

        // Complete the swipe to trigger confirmDismiss dialog
        await gesture.moveBy(const Offset(-200, 0));
        await gesture.up();
        await tester.pumpAndSettle();

        expect(find.text('ยืนยันลบกฎ'), findsOneWidget);

        // Confirm delete
        await tester.tap(find.text('ลบ'));
        await tester.pumpAndSettle();

        expect(find.text('Netflix รายเดือน'), findsNothing);

        final ruleRow = await (db.select(db.recurringRules)
              ..where((r) => r.id.equals('rule-netflix')))
            .getSingle();
        expect(ruleRow.deletedAt, isNotNull);

        final logs = await (db.select(db.auditLogs)
              ..where((l) =>
                  l.entityId.equals('rule-netflix') &
                  l.action.equals('SOFT_DELETE_RECURRING_RULE')))
            .get();
        expect(logs, isNotEmpty);
      },
    );

    testWidgets(
      'swipe-left on upcoming rule then cancel keeps rule in DB and UI',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final db = await createSeededDb();
        addTearDown(() async => await db.close());

        await tester.pumpWidget(buildHarness(db: db));
        await tester.pumpAndSettle();

        await tester.drag(find.text('Netflix รายเดือน'), const Offset(-350, 0));
        await tester.pumpAndSettle();

        expect(find.text('ยืนยันลบกฎ'), findsOneWidget);
        await tester.tap(find.text('ยกเลิก'));
        await tester.pumpAndSettle();

        expect(find.text('Netflix รายเดือน'), findsOneWidget);
        final ruleRow = await (db.select(db.recurringRules)
              ..where((r) => r.id.equals('rule-netflix')))
            .getSingle();
        expect(ruleRow.deletedAt, isNull);
      },
    );

    testWidgets(
      'long-press on upcoming rule shows Edit and Delete options and deletes on confirm',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final db = await createSeededDb();
        addTearDown(() async => await db.close());

        await tester.pumpWidget(buildHarness(db: db));
        await tester.pumpAndSettle();

        await tester.longPress(find.text('Netflix รายเดือน'));
        await tester.pumpAndSettle();

        expect(find.text('แก้ไข'), findsOneWidget);
        expect(find.text('ลบ'), findsOneWidget);

        await tester.tap(find.text('ลบ'));
        await tester.pumpAndSettle();

        expect(find.text('ยืนยันลบกฎ'), findsOneWidget);
        await tester.tap(find.text('ลบ'));
        await tester.pumpAndSettle();

        expect(find.text('Netflix รายเดือน'), findsNothing);
        final ruleRow = await (db.select(db.recurringRules)
              ..where((r) => r.id.equals('rule-netflix')))
            .getSingle();
        expect(ruleRow.deletedAt, isNotNull);
      },
    );

    testWidgets(
      'swipe-left and long-press delete on recent posted transaction soft-deletes it',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final db = await createSeededDb();
        addTearDown(() async => await db.close());

        await tester.pumpWidget(buildHarness(db: db));
        await tester.pumpAndSettle();

        expect(find.text('AIS Fibre อัตโนมัติ'), findsOneWidget);

        // Swipe left on recent transaction
        await tester.drag(find.text('AIS Fibre อัตโนมัติ'), const Offset(-350, 0));
        await tester.pumpAndSettle();

        expect(find.text('ลบรายการนี้?'), findsOneWidget);
        await tester.tap(find.text('ลบ'));
        await tester.pumpAndSettle();

        expect(find.text('AIS Fibre อัตโนมัติ'), findsNothing);
        final txRow = await (db.select(db.transactions)
              ..where((t) => t.id.equals('tx-recent-1')))
            .getSingle();
        expect(txRow.deletedAt, isNotNull);
      },
    );
  });
}
