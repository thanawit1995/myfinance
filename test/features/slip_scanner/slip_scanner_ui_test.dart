import 'dart:convert';
import 'package:drift/drift.dart' hide isNotNull, isNull, Column;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/core/database/connection/connection.dart';
import 'package:myfinance/core/database/database_provider.dart';
import 'package:myfinance/core/sync/auth_service.dart'
    show AuthService, authServiceProvider, currentUserProvider;
import 'package:myfinance/core/theme/app_theme_style.dart';
import 'package:myfinance/core/theme/lumi_theme.dart';
import 'package:myfinance/core/theme/vault_theme.dart';
import 'package:myfinance/features/settings/presentation/settings_screen.dart';
import 'package:myfinance/features/slip_scanner/data/gemini_slip_scanner_service.dart';
import 'package:myfinance/features/slip_scanner/domain/slip_parse_result.dart';
import 'package:myfinance/features/slip_scanner/presentation/slip_scan_review_sheet.dart';
import 'package:myfinance/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAuthService implements AuthService {
  @override
  bool get isLoggedIn => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  // Valid 1x1 transparent PNG
  final png1x1 = Uint8List.fromList(const [
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
    0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
    0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
    0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
    0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
    0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
  ]);

  setUpAll(() async {
    FlutterSecureStorage.setMockInitialValues({});
    await initializeDateFormatting('th', null);
    await initializeDateFormatting('th_TH', null);
    await initializeDateFormatting('en_US', null);
  });

  Future<AppDatabase> createSeededDb() async {
    final db = AppDatabase.forTesting(inMemoryConnection());
    final now = DateTime(2026, 12, 18, 12, 0);

    await db.into(db.accounts).insert(
          AccountsCompanion.insert(
            id: 'acc-kbank',
            name: 'KBank',
            accountType: 'bank',
            currencyCode: 'THB',
            isDomestic: true,
            icon: const Value('bank:kbank'),
            isDefault: const Value(true),
            createdAt: now,
            updatedAt: now,
          ),
        );

    await db.into(db.categories).insert(
          CategoriesCompanion.insert(
            id: 'cat-food',
            nameTh: 'อาหารและเครื่องดื่ม',
            nameEn: 'Food & Drink',
            categoryType: 'expense',
            isSystem: const Value(true),
            createdAt: now,
            updatedAt: now,
          ),
        );

    // Existing transaction with matching slip ref for duplicate detection test
    await db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            id: 'tx-existing-slip',
            transactionType: 'expense',
            sourceAccountId: const Value('acc-kbank'),
            categoryId: const Value('cat-food'),
            amountOriginalSatang: 18500,
            currencyCode: 'THB',
            amountThbSatang: 18500,
            tag: const Value('slip_ref:DUPREF123'),
            transactionDate: now,
            note: const Value('Coffee'),
            createdAt: now,
            updatedAt: now,
          ),
        );

    return db;
  }

  Widget wrapApp({
    required AppDatabase db,
    required AppThemeStyle style,
    required ThemeMode mode,
    required Widget home,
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
        routes: {
          '/login': (_) => const Scaffold(body: Center(child: Text('LoginStub'))),
        },
        home: home,
      ),
    );
  }

  group('SettingsScreen API key removal tests', () {
    testWidgets('hides slip scanner API key menu on Android',
        variant: TargetPlatformVariant.only(TargetPlatform.android),
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final db = await createSeededDb();
      addTearDown(db.close);

      await tester.pumpWidget(
        wrapApp(
          db: db,
          style: AppThemeStyle.vault,
          mode: ThemeMode.light,
          home: SettingsScreen(
            currentLocale: const Locale('th'),
            onLocaleChanged: (_) {},
            currentThemeMode: ThemeMode.light,
            onThemeModeChanged: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('settings_slip_scanner_tile')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('hides slip scanner API key menu on Windows desktop',
        variant: TargetPlatformVariant.only(TargetPlatform.windows),
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final db = await createSeededDb();
      addTearDown(db.close);

      await tester.pumpWidget(
        wrapApp(
          db: db,
          style: AppThemeStyle.lumi,
          mode: ThemeMode.dark,
          home: SettingsScreen(
            currentLocale: const Locale('th'),
            onLocaleChanged: (_) {},
            currentThemeMode: ThemeMode.dark,
            onThemeModeChanged: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('settings_slip_scanner_tile')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('SlipScanReviewSheet widget tests', () {
    testWidgets(
        'displays extracted slip fields, duplicate warning, and returns SlipParseResult across 4 color modes',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final db = await createSeededDb();
      addTearDown(db.close);

      final combos = [
        (AppThemeStyle.vault, ThemeMode.light),
        (AppThemeStyle.vault, ThemeMode.dark),
        (AppThemeStyle.lumi, ThemeMode.light),
        (AppThemeStyle.lumi, ThemeMode.dark),
      ];

      for (final (style, mode) in combos) {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final svc = GeminiSlipScannerService(
          accessTokenProvider: () => 'test-jwt',
          httpClient: MockClient(
            (_) async => http.Response(
              jsonEncode({
                'output_text': jsonEncode({
                  'is_bank_slip': true,
                  'amount_thb': 185,
                  'fee_thb': 0,
                  'date_ce': '2026-12-18',
                  'time_24h': '12:00',
                  'sender_bank': 'KBANK',
                  'recipient_name': 'Starbucks',
                  'memo': 'Coffee',
                  'trans_ref': 'DUPREF123',
                  'transaction_type': 'expense',
                  'suggested_category_id': 'cat-food',
                  'confidence': 0.99,
                }),
              }),
              200,
            ),
          ),
        );

        SlipParseResult? returned;
        await tester.pumpWidget(
          wrapApp(
            db: db,
            style: style,
            mode: mode,
            home: Builder(
              builder: (ctx) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () async {
                      returned = await SlipScanReviewSheet.show(
                        ctx,
                        imageBytes: png1x1,
                        mimeType: 'image/png',
                        scannerService: svc,
                      );
                    },
                    child: const Text('OpenReview'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('OpenReview'));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('slip_duplicate_warning')), findsOneWidget);
        expect(find.text('Starbucks'), findsOneWidget);
        expect(find.text('฿185.00'), findsOneWidget);

        await tester.tap(find.byKey(const Key('slip_apply_btn')));
        await tester.pumpAndSettle();

        expect(returned, isNotNull);
        expect(returned!.amountSatang, 18500);
        expect(returned!.matchedAccountId, 'acc-kbank');
        expect(returned!.suggestedCategoryId, 'cat-food');
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('prompts sign-in without showing any API key settings when authRequired',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final db = await createSeededDb();
      addTearDown(db.close);

      final svc = GeminiSlipScannerService(
        accessTokenProvider: () => null,
        httpClient: MockClient((_) async => http.Response('{}', 200)),
      );

      await tester.pumpWidget(
        wrapApp(
          db: db,
          style: AppThemeStyle.vault,
          mode: ThemeMode.light,
          home: Builder(
            builder: (ctx) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => SlipScanReviewSheet.show(
                    ctx,
                    imageBytes: png1x1,
                    mimeType: 'image/png',
                    scannerService: svc,
                  ),
                  child: const Text('OpenReview'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('OpenReview'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('slip_sign_in_btn')), findsOneWidget);
      expect(find.byKey(const Key('slip_open_settings_btn')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows server unavailable message and retry button without API key settings',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final db = await createSeededDb();
      addTearDown(db.close);

      final svc = GeminiSlipScannerService(
        accessTokenProvider: () => 'test-jwt',
        httpClient: MockClient(
          (_) async => http.Response(
            jsonEncode({'error_code': 'server_not_configured'}),
            503,
          ),
        ),
      );

      await tester.pumpWidget(
        wrapApp(
          db: db,
          style: AppThemeStyle.lumi,
          mode: ThemeMode.dark,
          home: Builder(
            builder: (ctx) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => SlipScanReviewSheet.show(
                    ctx,
                    imageBytes: png1x1,
                    mimeType: 'image/png',
                    scannerService: svc,
                  ),
                  child: const Text('OpenReview'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('OpenReview'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('slip_retry_btn')), findsOneWidget);
      expect(find.byKey(const Key('slip_open_settings_btn')), findsNothing);
      expect(
        find.textContaining('บริการสแกนสลิปบนเซิร์ฟเวอร์ยังไม่พร้อมใช้งาน'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows AI failure message instead of no-internet when proxy returns 502 upstream_error',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final db = await createSeededDb();
      addTearDown(db.close);

      final svc = GeminiSlipScannerService(
        accessTokenProvider: () => 'test-jwt',
        httpClient: MockClient(
          (_) async => http.Response(
            jsonEncode({'error_code': 'upstream_error'}),
            502,
          ),
        ),
      );

      await tester.pumpWidget(
        wrapApp(
          db: db,
          style: AppThemeStyle.vault,
          mode: ThemeMode.dark,
          home: Builder(
            builder: (ctx) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => SlipScanReviewSheet.show(
                    ctx,
                    imageBytes: png1x1,
                    mimeType: 'image/png',
                    scannerService: svc,
                  ),
                  child: const Text('OpenReview'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('OpenReview'));
      await tester.pumpAndSettle();

      expect(find.textContaining('ไม่สามารถอ่านสลิปได้ชั่วคราว'), findsOneWidget);
      expect(find.textContaining('ไม่มีอินเทอร์เน็ต'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
