import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';
import 'package:myfinance/core/database/database_provider.dart';
import 'package:myfinance/core/theme/vault_theme.dart';
import 'package:myfinance/core/widgets/wht_quick_rate_chips.dart';
import 'package:myfinance/features/investments/presentation/portfolio_screen.dart';
import 'package:myfinance/features/transactions/presentation/transaction_list_screen.dart';
import 'package:myfinance/l10n/app_localizations.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('th', null);
    await initializeDateFormatting('th_TH', null);
    await initializeDateFormatting('en_US', null);
  });

  Widget wrapWithApp(Widget child, {AppDatabase? db, bool dark = false}) {
    final app = MaterialApp(
      locale: const Locale('th'),
      theme: dark ? VaultTheme.darkTheme : VaultTheme.lightTheme,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('th'), Locale('en')],
      home: child,
    );
    if (db == null) return app;
    return ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
      ],
      child: app,
    );
  }

  group('WhtQuickRateChips', () {
    testWidgets('tapping 5%, 7%, and 10% computes exact satang in light & dark themes', (tester) async {
      for (final isDark in [false, true]) {
        int? lastRate;
        int? lastSatang;

        await tester.pumpWidget(
          wrapWithApp(
            dark: isDark,
            Scaffold(
              body: StatefulBuilder(
                builder: (ctx, setState) => WhtQuickRateChips(
                  baseSatang: 1000000, // 10,000 THB
                  currentWhtSatang: lastSatang ?? 0,
                  onSelectRate: (rate, satang) {
                    setState(() {
                      lastRate = rate;
                      lastSatang = satang;
                    });
                  },
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('wht_rate_chip_5')));
        await tester.pump();
        expect(lastRate, 5);
        expect(lastSatang, 50000);

        await tester.tap(find.byKey(const Key('wht_rate_chip_7')));
        await tester.pump();
        expect(lastRate, 7);
        expect(lastSatang, 70000);

        await tester.tap(find.byKey(const Key('wht_rate_chip_10')));
        await tester.pump();
        expect(lastRate, 10);
        expect(lastSatang, 100000);

        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('stays compact, single-row, and labelless inside narrow 280px container', (tester) async {
      final scenarios = <({
        String name,
        List<int> rates,
        bool showClearChip,
        List<Key> chipKeys,
      })>[
        (
          name: 'default 3 rates',
          rates: const [5, 7, 10],
          showClearChip: false,
          chipKeys: const [
            Key('wht_rate_chip_5'),
            Key('wht_rate_chip_7'),
            Key('wht_rate_chip_10'),
          ],
        ),
        (
          name: 'foreign dividend 4 rates',
          rates: const [5, 7, 10, 15],
          showClearChip: false,
          chipKeys: const [
            Key('wht_rate_chip_5'),
            Key('wht_rate_chip_7'),
            Key('wht_rate_chip_10'),
            Key('wht_rate_chip_15'),
          ],
        ),
        (
          name: 'batch mode with clear chip',
          rates: const [5, 7, 10],
          showClearChip: true,
          chipKeys: const [
            Key('wht_rate_chip_0'),
            Key('wht_rate_chip_5'),
            Key('wht_rate_chip_7'),
            Key('wht_rate_chip_10'),
          ],
        ),
      ];

      for (final s in scenarios) {
        await tester.pumpWidget(
          wrapWithApp(
            Scaffold(
              body: SizedBox(
                width: 280,
                child: WhtQuickRateChips(
                  baseSatang: 1000000,
                  currentWhtSatang: 0,
                  rates: s.rates,
                  showClearChip: s.showClearChip,
                  onClear: () {},
                  onSelectRate: (_, _) {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: s.name);
        expect(find.text('คำนวณอัตโนมัติ'), findsNothing, reason: s.name);

        final firstCenterY = tester.getCenter(find.byKey(s.chipKeys.first)).dy;
        for (final key in s.chipKeys) {
          final rect = tester.getRect(find.byKey(key));
          expect(rect.height, lessThanOrEqualTo(28.0), reason: '${s.name} height for $key');
          expect(
            (rect.center.dy - firstCenterY).abs(),
            lessThanOrEqualTo(0.5),
            reason: '${s.name} alignment for $key',
          );
        }
      }
    });
  });

  group('Dividend lock & tracking UI', () {
    late AppDatabase db;
    late String accountId;
    late String assetId;
    late String incomeId;

    setUp(() async {
      db = AppDatabase.forTesting(inMemoryConnection());
      final now = DateTime.now();
      accountId = 'acc-div-ui';
      assetId = 'asset-ptt-ui';

      await db.into(db.accounts).insert(
            AccountsCompanion.insert(
              id: accountId,
              name: 'KBANK',
              accountType: 'bank',
              currencyCode: 'THB',
              isDomestic: true,
              createdAt: now,
              updatedAt: now,
            ),
          );

      await db.investmentsDao.createAsset(
        AssetsCompanion.insert(
          id: assetId,
          symbol: 'PTT',
          name: 'PTT Public Company',
          assetType: 'thai_stock',
          currencyCode: 'THB',
          defaultAccountId: accountId,
          createdAt: now,
          updatedAt: now,
        ),
      );

      incomeId = await db.investmentsDao.recordInvestmentIncome(
        assetId: assetId,
        accountId: accountId,
        incomeType: 'dividend',
        incomeDate: DateTime(now.year, now.month, 10),
        grossAmountOriginalSatang: 100000, // 1,000 THB
        currencyCode: 'THB',
        fxRate: Decimal.one,
        withholdingTaxThbSatang: 10000, // 100 THB
        dividendTaxCreditSatang: 25000,
        netAmountThbSatang: 90000, // 900 THB
        isForeignIncome: false,
        note: 'เงินปันผล PTT Q1',
      );
    });

    tearDown(() async {
      await db.close();
    });

    testWidgets('TransactionListScreen locks both tap and long-press on investment_income', (tester) async {
      await tester.pumpWidget(wrapWithApp(const TransactionListScreen(), db: db));
      await tester.pumpAndSettle();

      final rowFinder = find.text('เงินปันผล PTT Q1');
      expect(rowFinder, findsOneWidget);

      // 1. Tap opens locked read-only dialog (no EditTransactionDialog)
      await tester.tap(rowFinder);
      await tester.pumpAndSettle();
      expect(find.text('ไปที่เมนูลงทุน'), findsOneWidget);
      await tester.tap(find.text('ปิด'));
      await tester.pumpAndSettle();

      // 2. Long-press hides Edit & Duplicate and shows Manage in Investments
      await tester.longPress(rowFinder);
      await tester.pumpAndSettle();
      expect(find.text('แก้ไขรายการ'), findsNothing);
      expect(find.text('ทำซ้ำรายการ (Duplicate)'), findsNothing);
      expect(find.text('จัดการในหน้าการลงทุน'), findsOneWidget);
      expect(find.text('แก้ไขข้อมูลและภาษีได้ที่แท็บปันผล/ดอกเบี้ย'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Flush Drift's Duration.zero stream cleanup timer before test exits.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 10));
    });

    testWidgets('PortfolioScreen Dividends tab shows summary totals and edit/delete actions', (tester) async {
      await tester.pumpWidget(
        wrapWithApp(const PortfolioScreen(initialTab: 3), db: db),
      );
      await tester.pumpAndSettle();

      expect(find.text('ปันผล/ดอกเบี้ย'), findsOneWidget);
      expect(find.text('ปันผล/ดอกเบี้ยสุทธิรวม'), findsOneWidget);
      expect(find.text('PTT'), findsOneWidget);
      expect(find.text('+฿900.00'), findsWidgets);

      // Tap dividend row to open action sheet
      await tester.tap(find.byKey(Key('dividend_row_$incomeId')));
      await tester.pumpAndSettle();

      expect(find.text('แก้ไขรายการปันผล'), findsOneWidget);
      expect(find.text('ลบรายการปันผล'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
