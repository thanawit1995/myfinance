import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/daos/insurance_dao.dart';
import 'package:myfinance/core/theme/lumi_theme.dart';
import 'package:myfinance/features/home/presentation/widgets/lumi/budget_hero_card.dart';
import 'package:myfinance/features/home/presentation/widgets/lumi/credit_card_card.dart';
import 'package:myfinance/features/home/presentation/widgets/lumi/financial_overview_card.dart';
import 'package:myfinance/features/home/presentation/widgets/lumi/lumi_desktop_layout.dart';
import 'package:myfinance/features/home/presentation/widgets/lumi/lumi_tip_card.dart';
import 'package:myfinance/features/home/presentation/widgets/lumi/portfolio_card.dart';
import 'package:myfinance/features/home/presentation/widgets/lumi/recent_activity_card.dart';
import 'package:myfinance/features/budget/presentation/widgets/expense_trend_projection_chart.dart';
import 'package:myfinance/l10n/app_localizations.dart';

void main() {
  testWidgets('LumiDesktopLayout renders all 6 core cards in 2-column desktop layout', (tester) async {
    // Set screen size to Desktop (1280 x 900)
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    bool budgetTapped = false;
    bool summaryTapped = false;

    final dummyBundle = LumiHomeDataBundle(
      netWorthSatang: 35000000,
      momChangePercent: 4.5,
      cashFlowMonthSatang: 1500000,
      totalIncomeSatang: 4500000,
      totalExpenseSatang: 3000000,
      remainingBudgetSatang: 2500000,
      totalBudgetSatang: 5500000,
      portfolioValueSatang: 20000000,
      portfolioReturnPercent: 8.2,
      creditCardCurrentDebtSatang: 1250000,
      creditCardNextCloseText: 'ตัดรอบในอีก 5 วัน',
      recentTransactions: [],
      attentionMessage: 'ใช้เงินได้เฉลี่ยวันละ ฿850 จนถึงสิ้นเดือน',
      attentionIsWarning: false,
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: LumiTheme.lightTheme,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [
            Locale('th'),
            Locale('en'),
          ],
          locale: const Locale('th'),
          home: Scaffold(
            body: LumiDesktopLayout(
              data: dummyBundle,
              headerWidget: const Text('Lumi Header Test'),
              onNavigateToBudget: () => budgetTapped = true,
            onNavigateToMoney: () {},
            onNavigateToInvest: () {},
            onNavigateToCreditCards: () {},
            onNavigateToPlan: () {},
            onViewMonthlySummary: () => summaryTapped = true,
            onAddTransaction: () {},
          ),
        ),
      ),
    ));

    await tester.pumpAndSettle();

    // Verify borderless Lumi sections render with unified 5-row Financial Overview
    expect(find.byType(BudgetHeroCard), findsOneWidget);
    expect(find.text('เงินที่ใช้ได้ในเดือนนี้'), findsOneWidget);

    expect(find.byType(LumiTipCard), findsOneWidget);
    expect(find.text('ใช้เงินได้เฉลี่ยวันละ ฿850 จนถึงสิ้นเดือน'), findsOneWidget);

    expect(find.byType(ExpenseTrendProjectionCard), findsOneWidget);
    expect(find.text('แนวโน้มรายจ่าย'), findsOneWidget);

    expect(find.byType(FinancialOverviewCard), findsOneWidget);
    expect(find.text('ภาพรวมสถานะการเงิน'), findsOneWidget);
    expect(find.text('เงินสด/เงินฝาก'), findsOneWidget);
    expect(find.text('พอร์ตลงทุน'), findsOneWidget);
    expect(find.text('บัตรเครดิต'), findsOneWidget);
    expect(find.text('เงินค้างรับ'), findsOneWidget);
    expect(find.text('สะสมประกัน'), findsOneWidget);

    // Standalone PortfolioCard & CreditCardCard must NOT appear separately
    expect(find.byType(PortfolioCard), findsNothing);
    expect(find.byType(CreditCardCard), findsNothing);

    expect(find.byType(RecentActivityCard), findsOneWidget);
    expect(find.text('บันทึกรายการล่าสุด'), findsOneWidget);

    // Verify LumiTipCard speech bubble sits directly below BudgetHeroCard
    final heroRect = tester.getRect(find.byType(BudgetHeroCard));
    final tipRect = tester.getRect(find.byType(LumiTipCard));
    expect(tipRect.top, greaterThanOrEqualTo(heroRect.bottom));
    expect(tipRect.top - heroRect.bottom, lessThanOrEqualTo(8.0));

    // Test interactivity: Tap budget card
    await tester.tap(find.byType(BudgetHeroCard));
    expect(budgetTapped, isTrue);

    // Test interactivity: Tap view monthly summary via Expense Trend chart
    await tester.tap(find.text('แนวโน้มรายจ่าย'));
    expect(summaryTapped, isTrue);
  });

  group('BudgetHeroCard Mascot Dynamic Emotion Tests', () {
    Widget buildCard({
      required int remainingSatang,
      required int totalBudgetSatang,
      required int totalExpenseSatang,
      ThemeData? theme,
    }) {
      return ProviderScope(
        child: MaterialApp(
          theme: theme ?? LumiTheme.lightTheme,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('th')],
          locale: const Locale('th'),
          home: Scaffold(
            body: BudgetHeroCard(
              remainingSatang: remainingSatang,
              totalBudgetSatang: totalBudgetSatang,
              totalExpenseSatang: totalExpenseSatang,
              onTap: () {},
            ),
          ),
        ),
      );
    }

    testWidgets('displays Smile mascot when remaining budget > 20%', (tester) async {
      // 5,000 THB remaining out of 10,000 THB (50% remaining)
      await tester.pumpWidget(buildCard(
        remainingSatang: 500000,
        totalBudgetSatang: 1000000,
        totalExpenseSatang: 500000,
      ));
      await tester.pumpAndSettle();

      final imageFinder = find.byWidgetPredicate(
        (widget) => widget is Image && widget.image is AssetImage && (widget.image as AssetImage).assetName == 'assets/images/lumi_mascot_smile.png',
      );
      expect(imageFinder, findsOneWidget);
    });

    testWidgets('displays Warning mascot when remaining budget <= 20%', (tester) async {
      // 1,500 THB remaining out of 10,000 THB (15% remaining)
      await tester.pumpWidget(buildCard(
        remainingSatang: 150000,
        totalBudgetSatang: 1000000,
        totalExpenseSatang: 850000,
      ));
      await tester.pumpAndSettle();

      final imageFinder = find.byWidgetPredicate(
        (widget) => widget is Image && widget.image is AssetImage && (widget.image as AssetImage).assetName == 'assets/images/lumi_mascot_warning.png',
      );
      expect(imageFinder, findsOneWidget);
    });

    testWidgets('displays Shock mascot when over budget (remaining < 0)', (tester) async {
      // -500 THB remaining out of 10,000 THB (overspent)
      await tester.pumpWidget(buildCard(
        remainingSatang: -50000,
        totalBudgetSatang: 1000000,
        totalExpenseSatang: 1050000,
      ));
      await tester.pumpAndSettle();

      final imageFinder = find.byWidgetPredicate(
        (widget) => widget is Image && widget.image is AssetImage && (widget.image as AssetImage).assetName == 'assets/images/lumi_mascot_shock.png',
      );
      expect(imageFinder, findsOneWidget);
    });

    testWidgets('displays Smile (Dark) mascot when remaining budget > 20% in dark mode', (tester) async {
      await tester.pumpWidget(buildCard(
        remainingSatang: 500000,
        totalBudgetSatang: 1000000,
        totalExpenseSatang: 500000,
        theme: LumiTheme.darkTheme,
      ));
      await tester.pumpAndSettle();

      final imageFinder = find.byWidgetPredicate(
        (widget) => widget is Image && widget.image is AssetImage && (widget.image as AssetImage).assetName == 'assets/images/lumi_mascot_smile_dark.png',
      );
      expect(imageFinder, findsOneWidget);
    });

    testWidgets('displays Warning (Dark) mascot when remaining budget <= 20% in dark mode', (tester) async {
      await tester.pumpWidget(buildCard(
        remainingSatang: 150000,
        totalBudgetSatang: 1000000,
        totalExpenseSatang: 850000,
        theme: LumiTheme.darkTheme,
      ));
      await tester.pumpAndSettle();

      final imageFinder = find.byWidgetPredicate(
        (widget) => widget is Image && widget.image is AssetImage && (widget.image as AssetImage).assetName == 'assets/images/lumi_mascot_warning_dark.png',
      );
      expect(imageFinder, findsOneWidget);
    });

    testWidgets('displays Shock (Dark) mascot when over budget in dark mode', (tester) async {
      await tester.pumpWidget(buildCard(
        remainingSatang: -50000,
        totalBudgetSatang: 1000000,
        totalExpenseSatang: 1050000,
        theme: LumiTheme.darkTheme,
      ));
      await tester.pumpAndSettle();

      final imageFinder = find.byWidgetPredicate(
        (widget) => widget is Image && widget.image is AssetImage && (widget.image as AssetImage).assetName == 'assets/images/lumi_mascot_shock_dark.png',
      );
      expect(imageFinder, findsOneWidget);
    });
  });

  group('Lumi Mobile Borderless Layout Tests (Light & Dark)', () {
    for (final isDark in [false, true]) {
      testWidgets('renders mobile borderless layout cleanly without overflow (isDark=$isDark)', (tester) async {
        // Simulate OPPO Find X9 narrow vertical screen
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final bundle = LumiHomeDataBundle(
          netWorthSatang: 85000000,
          momChangePercent: 3.2,
          cashFlowMonthSatang: 2400000,
          totalIncomeSatang: 6500000,
          totalExpenseSatang: 4100000,
          remainingBudgetSatang: 1400000,
          totalBudgetSatang: 5500000,
          portfolioValueSatang: 55794439,
          portfolioReturnPercent: -5.07,
          creditCardCurrentDebtSatang: 1250000,
          creditCardNextCloseText: 'ปิดยอด 25 ธ.ค.',
          recentTransactions: const [],
          attentionMessage: 'ใช้จ่ายตามแผนได้ดีมาก',
          attentionIsWarning: false,
        );

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: isDark ? LumiTheme.darkTheme : LumiTheme.lightTheme,
              localizationsDelegates: const [
                AppLocalizations.delegate,
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              supportedLocales: const [Locale('th'), Locale('en')],
              locale: const Locale('th'),
              home: Scaffold(
                body: LumiDesktopLayout(
                  data: bundle,
                  headerWidget: const Text('OURS Header'),
                  onNavigateToBudget: () {},
                  onNavigateToMoney: () {},
                  onNavigateToInvest: () {},
                  onNavigateToCreditCards: () {},
                  onNavigateToPlan: () {},
                  onViewMonthlySummary: () {},
                  onAddTransaction: () {},
                ),
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(BudgetHeroCard), findsOneWidget);
        expect(find.byType(LumiTipCard), findsOneWidget);
        expect(find.byType(ExpenseTrendProjectionCard), findsOneWidget);
        expect(find.byType(FinancialOverviewCard), findsOneWidget);
        expect(find.byType(RecentActivityCard), findsOneWidget);
        expect(find.text('พอร์ตลงทุน'), findsOneWidget);
        expect(find.text('บัตรเครดิต'), findsOneWidget);
        expect(find.byType(PortfolioCard), findsNothing);
        expect(find.byType(CreditCardCard), findsNothing);

        final heroRect = tester.getRect(find.byType(BudgetHeroCard));
        final tipRect = tester.getRect(find.byType(LumiTipCard));
        expect(tipRect.top, greaterThanOrEqualTo(heroRect.bottom));
        expect(tipRect.top - heroRect.bottom, lessThanOrEqualTo(8.0));
      });
    }

    for (final isDesktop in [true, false]) {
      for (final isDark in [false, true]) {
        testWidgets(
          'LumiDesktopLayout renders insurance due alert banner (${isDesktop ? "desktop" : "mobile"}, ${isDark ? "dark" : "light"})',
          (tester) async {
            tester.view.physicalSize = isDesktop ? const Size(1280, 900) : const Size(390, 844);
            tester.view.devicePixelRatio = 1.0;
            addTearDown(tester.view.resetPhysicalSize);

            final now = DateTime(2026, 12, 3);
            final policy = InsurancePolicy(
              id: 'pol-1',
              policyName: 'เมืองไทยประกันชีวิต ออมมั่งคั่ง 15/20',
              insuranceType: 'savings',
              sumInsuredSatang: 10000000,
              medicalCoverageSatang: 0,
              annualPremiumSatang: 4500000,
              dueDate: null,
              totalPeriods: 15,
              paymentDueDay: 10,
              paymentDueMonth: 12,
              note: null,
              createdAt: now,
              updatedAt: now,
              deletedAt: null,
              syncVersion: 1,
            );

            final dueItem = PolicyProgress(
              policy: policy,
              paidPeriods: 2,
              totalPeriods: 15,
              totalPaidSatang: 9000000,
              remainingSatang: 58500000,
              isPaidForCurrentYear: false,
              nextDueDate: DateTime(2026, 12, 10),
              daysUntilDue: 7,
            );

            InsurancePolicy? paidPolicy;

            final bundle = LumiHomeDataBundle(
              netWorthSatang: 120000000,
              momChangePercent: 3.1,
              cashFlowMonthSatang: 2500000,
              totalIncomeSatang: 6500000,
              totalExpenseSatang: 4000000,
              remainingBudgetSatang: 1500000,
              totalBudgetSatang: 5500000,
              portfolioValueSatang: 50000000,
              portfolioReturnPercent: 6.4,
              creditCardCurrentDebtSatang: 1000000,
              creditCardNextCloseText: 'ปิดยอด 25 ธ.ค.',
              recentTransactions: const [],
              attentionMessage: 'ใช้จ่ายตามแผนได้ดีมาก',
              attentionIsWarning: false,
              upcomingDuePolicies: [dueItem],
            );

            await tester.pumpWidget(
              ProviderScope(
                child: MaterialApp(
                  theme: isDark ? LumiTheme.darkTheme : LumiTheme.lightTheme,
                  localizationsDelegates: const [
                    AppLocalizations.delegate,
                    GlobalMaterialLocalizations.delegate,
                    GlobalWidgetsLocalizations.delegate,
                    GlobalCupertinoLocalizations.delegate,
                  ],
                  supportedLocales: const [Locale('th'), Locale('en')],
                  locale: const Locale('th'),
                  home: Scaffold(
                    body: LumiDesktopLayout(
                      data: bundle,
                      headerWidget: const Text('OURS Header'),
                      onNavigateToBudget: () {},
                      onNavigateToMoney: () {},
                      onNavigateToInvest: () {},
                      onNavigateToCreditCards: () {},
                      onNavigateToPlan: () {},
                      onViewMonthlySummary: () {},
                      onAddTransaction: () {},
                      onPayInsurancePremium: (p) => paidPolicy = p,
                    ),
                  ),
                ),
              ),
            );

            await tester.pumpAndSettle();

            expect(tester.takeException(), isNull);
            expect(find.text('ครบกำหนดชำระในอีก 7 วัน'), findsOneWidget);
            expect(find.text('เมืองไทยประกันชีวิต ออมมั่งคั่ง 15/20'), findsOneWidget);
            expect(find.textContaining('฿45,000.00'), findsOneWidget);
            expect(find.text('ชำระเบี้ย'), findsOneWidget);

            // BudgetHeroCard + LumiTipCard remain attached
            final heroRect = tester.getRect(find.byType(BudgetHeroCard));
            final tipRect = tester.getRect(find.byType(LumiTipCard));
            expect(tipRect.top - heroRect.bottom, lessThanOrEqualTo(8.0));

            await tester.tap(find.text('ชำระเบี้ย'));
            expect(paidPolicy?.id, 'pol-1');
          },
        );
      }
    }
  });
}

