import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/core/theme/vault_theme.dart';
import 'package:myfinance/features/budget/presentation/widgets/expense_trend_projection_chart.dart';
import 'package:myfinance/l10n/app_localizations.dart';

void main() {
  group('ExpenseTrendProjectionCard axis calculation & formatting', () {
    test('computeYAxis produces distinct 500 and 1k steps for zero/small values', () {
      final zeroAxis = ExpenseTrendProjectionCard.computeYAxis(0);
      expect(zeroAxis.maxY, 1000.0);
      expect(zeroAxis.interval, 500.0);

      final smallAxis = ExpenseTrendProjectionCard.computeYAxis(1000.0);
      expect(smallAxis.maxY, 1000.0);
      expect(smallAxis.interval, 500.0);
    });

    test('computeYAxis handles medium and large values cleanly', () {
      final medAxis = ExpenseTrendProjectionCard.computeYAxis(15000.0);
      expect(medAxis.interval, 5000.0);
      expect(medAxis.maxY, 15000.0);

      final largeAxis = ExpenseTrendProjectionCard.computeYAxis(2500000.0);
      expect(largeAxis.interval, 1000000.0);
      expect(largeAxis.maxY, 3000000.0);
    });

    test('formatYAxisLabel strips trailing .0 and formats k / M accurately', () {
      expect(ExpenseTrendProjectionCard.formatYAxisLabel(500), '500');
      expect(ExpenseTrendProjectionCard.formatYAxisLabel(1000), '1k');
      expect(ExpenseTrendProjectionCard.formatYAxisLabel(1500), '1.5k');
      expect(ExpenseTrendProjectionCard.formatYAxisLabel(20000), '20k');
      expect(ExpenseTrendProjectionCard.formatYAxisLabel(1000000), '1M');
      expect(ExpenseTrendProjectionCard.formatYAxisLabel(2500000), '2.5M');
    });

    testWidgets(
      'renders ฿0.00 with no budget cleanly on iPhone width without duplicate 1k labels',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          MaterialApp(
            theme: VaultTheme.lightTheme,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: const [Locale('th'), Locale('en')],
            locale: const Locale('th'),
            home: const Scaffold(
              body: Padding(
                padding: EdgeInsets.all(16),
                child: ExpenseTrendProjectionCard(
                  dailyExpenses: {},
                  currentDay: 13,
                  daysInMonth: 31,
                  totalExpenseSatang: 0,
                  totalBudgetSatang: 0,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('500'), findsOneWidget);
        expect(find.text('1k'), findsOneWidget);
        expect(find.text('1'), findsOneWidget);
        expect(find.text('10'), findsOneWidget);
        expect(find.text('20'), findsOneWidget);
        expect(find.text('31'), findsOneWidget);
      },
    );
  });
}
