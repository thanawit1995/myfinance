import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myfinance/core/services/local_custom_icon_store.dart';
import 'package:myfinance/core/theme/vault_theme.dart';
import 'package:myfinance/core/widgets/app_icon_selector.dart';
import 'package:myfinance/core/widgets/category_icon_helper.dart';
import 'package:myfinance/l10n/app_localizations.dart';

void main() {
  group('CategoryIconHelper, LocalCustomIconStore & AppIconSelector', () {
    testWidgets('resizeToSquarePng crops and resizes to 160x160 PNG', (tester) async {
      late Uint8List resizedBytes;
      await tester.runAsync(() async {
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        canvas.drawRect(
          const Rect.fromLTWH(0, 0, 300, 200),
          Paint()..color = const Color(0xFF1E88E5),
        );
        final pic = recorder.endRecording();
        final srcImage = await pic.toImage(300, 200);
        final rawData = await srcImage.toByteData(format: ui.ImageByteFormat.png);
        srcImage.dispose();

        final rawBytes = rawData!.buffer.asUint8List();
        resizedBytes = await LocalCustomIconStore.resizeToSquarePng(rawBytes, size: 160);

        final codec = await ui.instantiateImageCodec(resizedBytes);
        final frame = await codec.getNextFrame();
        expect(frame.image.width, 160);
        expect(frame.image.height, 160);
        frame.image.dispose();
        codec.dispose();
      });
    });

    testWidgets('renders bank:, ticker:, logo:, and local_icon: safely', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: VaultTheme.lightTheme,
          home: Scaffold(
            body: Row(
              children: [
                CategoryIconHelper.buildIconWidget('bank:cash', size: 32),
                CategoryIconHelper.buildIconWidget('ticker:BDMS', size: 32),
                CategoryIconHelper.buildIconWidget('logo:BTC|invalid-url', size: 32),
                CategoryIconHelper.buildIconWidget('local_icon:nonexistent.png', size: 32),
                CategoryIconHelper.buildIconWidget('savings', size: 24, color: Colors.blue),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('CASH'), findsOneWidget);
      expect(find.text('BDMS'), findsOneWidget);
      expect(find.text('BTC'), findsOneWidget);
      expect(find.byIcon(Icons.image_outlined), findsOneWidget);
      expect(find.byIcon(Icons.savings), findsOneWidget);
    });

    testWidgets('AppIconSelector shows Bank presets and local-only upload button', (tester) async {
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

      // Clear any expected network-image exception from HTTP disabled in flutter test
      tester.takeException();

      expect(find.text('อัปโหลดรูปภาพ (เก็บเฉพาะในเครื่องนี้)'), findsOneWidget);
      expect(find.text('ธนาคาร & แอปการเงิน'), findsOneWidget);
      expect(find.byIcon(Icons.add_photo_alternate_rounded), findsOneWidget);
    });
  });
}
