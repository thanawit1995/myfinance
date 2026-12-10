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
import 'package:myfinance/features/investments/presentation/portfolio_screen.dart';
import 'package:myfinance/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<AppDatabase> createSeededPortfolioDb({
    String symbol = 'BDMS',
    String name = 'Bangkok Dusit Medical Services',
  }) async {
    final db = AppDatabase.forTesting(inMemoryConnection());
    final now = DateTime(2026, 12, 4, 10, 0);

    await db.into(db.accounts).insert(
          AccountsCompanion.insert(
            id: 'acc-port-test',
            name: 'Dime! Save',
            accountType: 'bank',
            currencyCode: 'THB',
            isDomestic: true,
            createdAt: now,
            updatedAt: now,
          ),
        );

    await db.into(db.investmentPortfolios).insert(
          InvestmentPortfoliosCompanion.insert(
            id: 'port-1',
            name: 'พอร์ตเกษียณ DCA',
            description: const Value('Long-term retirement holdings'),
            createdAt: now,
            updatedAt: now,
          ),
        );

    await db.into(db.assets).insert(
          AssetsCompanion.insert(
            id: 'asset-bdms',
            symbol: symbol,
            name: name,
            assetType: 'thai_stock',
            currencyCode: 'THB',
            defaultAccountId: 'acc-port-test',
            createdAt: now,
            updatedAt: now,
          ),
        );

    await db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            id: 'tx-buy-bdms',
            transactionType: 'expense',
            amountOriginalSatang: 250000,
            currencyCode: 'THB',
            amountThbSatang: 250000,
            sourceAccountId: const Value('acc-port-test'),
            assetId: const Value('asset-bdms'),
            transactionDate: now,
            createdAt: now,
            updatedAt: now,
          ),
        );

    await db.into(db.investmentLots).insert(
          InvestmentLotsCompanion.insert(
            id: 'lot-bdms-1',
            assetId: 'asset-bdms',
            buyTransactionId: 'tx-buy-bdms',
            buyDate: now,
            quantity: '100.00000000',
            remainingQuantity: '100.00000000',
            costPerUnitOriginalSatang: 2500,
            fxRate: '1.000000',
            costPerUnitThbSatang: 2500,
            pricePerUnitOriginal: const Value('25.0000'),
            pricePerUnitThb: const Value('25.0000'),
            feeThbSatang: 0,
            totalCostThbSatang: const Value(250000),
            remainingCostThbSatang: const Value(250000),
            status: 'open',
            createdAt: now,
            updatedAt: now,
          ),
        );

    await db.into(db.assetPrices).insert(
          AssetPricesCompanion.insert(
            id: 'price-bdms-1',
            assetId: 'asset-bdms',
            priceDate: now,
            marketPriceOriginalSatang: 2800,
            fxRate: '1.000000',
            marketPriceThbSatang: 2800,
            createdAt: now,
            updatedAt: now,
          ),
        );

    return db;
  }

  Widget buildTestApp(AppDatabase db, ThemeData theme) {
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
        home: const PortfolioScreen(),
      ),
    );
  }

  group('Portfolio Holding Options & Quick Portfolio Assignment Tests', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    testWidgets(
      'Laptop (1280x720, Lumi Dark): holding sheet shows Edit Asset Info without clipping & Assign to Portfolio updates DB',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 720);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final db = await createSeededPortfolioDb();
        addTearDown(() async => db.close());

        await tester.pumpWidget(buildTestApp(db, LumiTheme.darkTheme));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        final verticalScroll = find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        ).first;
        await tester.scrollUntilVisible(find.text('BDMS').last, 200, scrollable: verticalScroll);
        await tester.pumpAndSettle();

        expect(find.text('BDMS'), findsWidgets);

        // Tap holding row -> opens scrollable modal bottom sheet
        await tester.tap(find.text('BDMS').last);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('จัดเข้าพอร์ตการลงทุน'), findsOneWidget);
        expect(find.text('แก้ไขข้อมูลสินทรัพย์'), findsOneWidget);

        await tester.ensureVisible(find.text('แก้ไขข้อมูลสินทรัพย์'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Tap "จัดเข้าพอร์ตการลงทุน" and assign BDMS to "พอร์ตเกษียณ DCA"
        await tester.ensureVisible(find.text('จัดเข้าพอร์ตการลงทุน'));
        await tester.tap(find.text('จัดเข้าพอร์ตการลงทุน'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('เลือกพอร์ตการลงทุน'), findsOneWidget);
        expect(find.text('พอร์ตเกษียณ DCA'), findsOneWidget);

        await tester.tap(find.text('พอร์ตเกษียณ DCA'));
        await tester.pumpAndSettle();

        final updatedAsset = await (db.select(db.assets)..where((a) => a.id.equals('asset-bdms'))).getSingle();
        expect(updatedAsset.portfolioId, 'port-1');
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'Mobile (390x844, VAULT Dark): holding row renders with 3-dot menu cleanly without RenderFlex overflow',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final db = await createSeededPortfolioDb(
          symbol: 'K-ATECH-SSF-LONGNAME',
          name: 'K-ATECH Global Technology Long Asset Fund',
        );
        addTearDown(() async => db.close());

        await tester.pumpWidget(buildTestApp(db, VaultTheme.darkTheme));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        final verticalScroll = find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        ).first;
        await tester.scrollUntilVisible(find.byIcon(Icons.more_vert).first, 200, scrollable: verticalScroll);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Tap the 3-dot PopupMenuButton on the holding row
        await tester.tap(find.byIcon(Icons.more_vert).first);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('จัดเข้าพอร์ตการลงทุน'), findsOneWidget);
        expect(find.text('แก้ไขข้อมูลสินทรัพย์'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'Laptop (1280x720) renders bottom sheet cleanly in both VAULT Light and Lumi Light themes',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 720);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        for (final theme in [VaultTheme.lightTheme, LumiTheme.lightTheme]) {
          final db = await createSeededPortfolioDb();
          await tester.pumpWidget(buildTestApp(db, theme));
          await tester.pumpAndSettle();

          final verticalScroll = find.byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          ).first;
          await tester.scrollUntilVisible(find.text('BDMS').last, 200, scrollable: verticalScroll);
          await tester.pumpAndSettle();
          await tester.tap(find.text('BDMS').last);
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(find.text('จัดเข้าพอร์ตการลงทุน'), findsOneWidget);
          expect(find.text('แก้ไขข้อมูลสินทรัพย์'), findsOneWidget);

          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
          await db.close();
        }
      },
    );

    testWidgets(
      'Mobile (390x844, Lumi Light): long fund ticker SCBGOLDH and sub-portfolio display cleanly without truncation',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final db = await createSeededPortfolioDb(
          symbol: 'SCBGOLDH',
          name: 'SCB Gold THB Hedge Fund',
        );
        await (db.update(db.assets)..where((a) => a.id.equals('asset-bdms')))
            .write(const AssetsCompanion(portfolioId: Value('port-1')));
        addTearDown(() async => db.close());

        await tester.pumpWidget(buildTestApp(db, LumiTheme.lightTheme));
        await tester.pumpAndSettle();

        final verticalScroll = find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        ).first;
        await tester.scrollUntilVisible(find.text('SCBGOLDH').first, 200, scrollable: verticalScroll);
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        final symbolFinder = find.text('SCBGOLDH').last;
        expect(symbolFinder, findsOneWidget);
        expect(tester.getSize(symbolFinder).width, greaterThan(110));
        final metaFinder = find.text('พอร์ตเกษียณ DCA').last;
        expect(metaFinder, findsOneWidget);
        expect(tester.getSize(metaFinder).width, greaterThan(140));
        expect(find.text('THB'), findsNothing);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );
  });
}
