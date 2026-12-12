import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/core/theme/vault_theme.dart';
import 'package:myfinance/core/widgets/app_icon_selector.dart';
import 'package:myfinance/core/widgets/category_icon_helper.dart';
import 'package:myfinance/l10n/app_localizations.dart';

void main() {
  group('CategoryIconHelper & AppIconSelector', () {
    testWidgets('renders bank:, ticker:, and logo: icon keys cleanly without exceptions', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: VaultTheme.lightTheme,
          home: Scaffold(
            body: Row(
              children: [
                CategoryIconHelper.buildIconWidget('bank:scb', size: 32),
                CategoryIconHelper.buildIconWidget('ticker:BDMS', size: 32),
                CategoryIconHelper.buildIconWidget('logo:BTC|invalid-url', size: 32),
                CategoryIconHelper.buildIconWidget('savings', size: 24, color: Colors.blue),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('SCB'), findsOneWidget);
      expect(find.text('BDMS'), findsOneWidget);
      expect(find.text('BTC'), findsOneWidget);
      expect(find.byIcon(Icons.savings), findsOneWidget);
    });

    testWidgets('AppIconSelector shows Bank presets and does NOT show custom image upload button', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: VaultTheme.darkTheme,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: const [Locale('th'), Locale('en')],
          locale: const Locale('th'),
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () => AppIconSelector.show(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('ธนาคาร & แอปการเงิน'), findsOneWidget);
      expect(find.text('KBANK'), findsOneWidget);
      expect(find.text('อัปโหลดรูปภาพจากเครื่อง (กำหนดเอง)'), findsNothing);
      expect(find.byIcon(Icons.add_photo_alternate_rounded), findsNothing);
    });
  });
}
