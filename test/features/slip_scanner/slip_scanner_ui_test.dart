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
import 'package:myfinance/features/slip_scanner/data/gemini_slip_config.dart';
import 'package:myfinance/features/slip_scanner/data/gemini_slip_scanner_service.dart';
import 'package:myfinance/features/slip_scanner/domain/slip_parse_result.dart';
import 'package:myfinance/features/slip_scanner/presentation/slip_scan_review_sheet.dart';
import 'package:myfinance/features/slip_scanner/presentation/slip_scanner_settings_screen.dart';
import 'package:myfinance/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAuthService implements AuthService {
  @override
  bool get isLoggedIn => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _InMemorySlipConfig extends GeminiSlipConfig {
  String? _key;
  String _model;

  _InMemorySlipConfig({String? initialKey, String initialModel = 'gemini-4-hydrogen'})
      : _key = initialKey,
        _model = initialModel;

  @override
  Future<String?> loadApiKey() async => _key;

  @override
  Future<bool> hasApiKey() async => _key != null && _key!.isNotEmpty;

  @override
  Future<void> saveApiKey(String apiKey) async {
    _key = apiKey.trim();
  }

  @override
  Future<void> clearApiKey() async {
    _key = null;
  }

  @override
  Future<String> loadModel() async => _model;

  @override
  Future<void> saveModel(String model) async {
    _model = model;
  }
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
        home: home,
      ),
    );
  }

  group('SlipScannerSettingsScreen widget tests', () {
    testWidgets('renders cleanly across all 4 color modes and mobile/desktop sizes',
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
      final sizes = [
        const Size(390, 844),
        const Size(1280, 900),
      ];

      for (final size in sizes) {
        for (final (style, mode) in combos) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          final cfg = _InMemorySlipConfig();
          final svc = GeminiSlipScannerService(
            config: cfg,
            httpClient: MockClient((_) async => http.Response('{}', 200)),
          );

          await tester.pumpWidget(
            wrapApp(
              db: db,
              style: style,
              mode: mode,
              home: SlipScannerSettingsScreen(
                config: cfg,
                scannerService: svc,
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('สแกนสลิปด้วย AI (Gemini)'), findsOneWidget);
          expect(find.byKey(const Key('slip_save_key_btn')), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      }
    });

    testWidgets('saves, tests, and clears Gemini API key cleanly', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final db = await createSeededDb();
      addTearDown(db.close);

      final cfg = _InMemorySlipConfig();
      final svc = GeminiSlipScannerService(
        config: cfg,
        httpClient: MockClient(
          (_) async => http.Response(jsonEncode({'output_text': 'OK'}), 200),
        ),
      );

      await tester.pumpWidget(
        wrapApp(
          db: db,
          style: AppThemeStyle.lumi,
          mode: ThemeMode.light,
          home: SlipScannerSettingsScreen(config: cfg, scannerService: svc),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('slip_api_key_field')),
        'AIzaTestKey12345',
      );
      await tester.tap(find.byKey(const Key('slip_test_btn')));
      await tester.pumpAndSettle();

      expect(await cfg.loadApiKey(), 'AIzaTestKey12345');
      expect(find.text('ตั้งค่า API Key แล้ว'), findsOneWidget);

      await tester.tap(find.byKey(const Key('slip_clear_key_btn')));
      await tester.pumpAndSettle();
      expect(await cfg.loadApiKey(), isNull);
      expect(find.text('ยังไม่ได้ตั้งค่า API Key'), findsOneWidget);
    });
  });

  group('SlipScanReviewSheet widget tests', () {
    testWidgets('displays extracted slip fields, duplicate warning, and returns SlipParseResult across 4 color modes',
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

        final cfg = _InMemorySlipConfig(initialKey: 'valid-test-key');
        final svc = GeminiSlipScannerService(
          config: cfg,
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
  });
}
