import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/features/slip_scanner/data/gemini_slip_scanner_service.dart';
import 'package:myfinance/features/slip_scanner/domain/slip_parse_result.dart';

void main() {
  final now = DateTime(2026, 12, 18, 10, 0);

  final sampleAccounts = [
    Account(
      id: 'acc-kbank',
      name: 'KBank Daily',
      accountType: 'bank',
      currencyCode: 'THB',
      isDomestic: true,
      closingDay: null,
      dueDay: null,
      creditLimitSatang: null,
      icon: 'bank:kbank',
      isDefault: true,
      isActive: true,
      createdAt: now,
      updatedAt: now,
      deletedAt: null,
      syncVersion: 1,
    ),
    Account(
      id: 'acc-scb',
      name: 'ไทยพาณิชย์ออมทรัพย์',
      accountType: 'bank',
      currencyCode: 'THB',
      isDomestic: true,
      closingDay: null,
      dueDay: null,
      creditLimitSatang: null,
      icon: null,
      isDefault: false,
      isActive: true,
      createdAt: now,
      updatedAt: now,
      deletedAt: null,
      syncVersion: 1,
    ),
  ];

  final sampleCategories = [
    Category(
      id: 'cat-food',
      nameTh: 'อาหารและเครื่องดื่ม',
      nameEn: 'Food & Drink',
      categoryType: 'expense',
      parentId: null,
      icon: null,
      color: null,
      isSystem: true,
      isActive: true,
      sortOrder: 1,
      excludeFromBudget: false,
      taxIncomeType: null,
      createdAt: now,
      updatedAt: now,
      deletedAt: null,
      syncVersion: 1,
    ),
  ];

  group('SlipParseResult helpers', () {
    test('parseMoneyToSatang parses formatted amounts via Decimal into integer satang', () {
      expect(SlipParseResult.parseMoneyToSatang(450), 45000);
      expect(SlipParseResult.parseMoneyToSatang('1,250.50'), 125050);
      expect(SlipParseResult.parseMoneyToSatang('฿ 89.25'), 8925);
      expect(SlipParseResult.parseMoneyToSatang('0.10'), 10);
      expect(SlipParseResult.parseMoneyToSatang('-50'), 0);
      expect(SlipParseResult.parseMoneyToSatang('invalid'), 0);
    });

    test('parseSlipDateTime converts Buddhist Era years to CE and preserves time', () {
      expect(
        SlipParseResult.parseSlipDateTime('2026-12-18', '14:35'),
        DateTime(2026, 12, 18, 14, 35),
      );
      expect(
        SlipParseResult.parseSlipDateTime('2569-12-18', '09:05'),
        DateTime(2026, 12, 18, 9, 5),
      );
    });

    test('normalizeBankId and matchSourceAccount match banks accurately', () {
      expect(SlipParseResult.normalizeBankId('K PLUS กสิกรไทย'), 'kbank');
      expect(SlipParseResult.normalizeBankId('014'), 'scb');
      expect(SlipParseResult.normalizeBankId('Krungthai NEXT'), 'ktb');
      expect(SlipParseResult.normalizeBankId('TrueMoney Wallet'), 'truemoney');

      final matchedIcon =
          SlipParseResult.matchSourceAccount(sampleAccounts, 'kbank');
      expect(matchedIcon?.id, 'acc-kbank');

      final matchedName =
          SlipParseResult.matchSourceAccount(sampleAccounts, 'scb');
      expect(matchedName?.id, 'acc-scb');
    });

    test('isDuplicateSlip detects matching slip_ref tag or near-identical timestamp+amount', () {
      final txs = [
        Transaction(
          id: 'tx-1',
          transactionType: 'expense',
          sourceAccountId: 'acc-kbank',
          destinationAccountId: null,
          categoryId: 'cat-food',
          assetId: null,
          importBatchId: null,
          amountOriginalSatang: 12500,
          currencyCode: 'THB',
          fxRate: '1.000000',
          amountThbSatang: 12500,
          feeThbSatang: 0,
          tag: 'slip_ref:REF998877',
          taxCategory: null,
          withholdingTaxSatang: 0,
          transactionDate: DateTime(2026, 12, 18, 12, 0),
          workPeriod: null,
          expectedAmountSatang: null,
          note: 'Coffee',
          isCleared: true,
          recurringRuleId: null,
          occurrenceKey: null,
          createdAt: now,
          updatedAt: now,
          deletedAt: null,
          syncVersion: 1,
        ),
      ];

      expect(
        SlipParseResult.isDuplicateSlip(
          txs,
          transRef: 'REF998877',
          amountSatang: 99900,
        ),
        isTrue,
      );
      expect(
        SlipParseResult.isDuplicateSlip(
          txs,
          transRef: 'OTHERREF',
          amountSatang: 12500,
          transactionDate: DateTime(2026, 12, 18, 12, 1),
        ),
        isTrue,
      );
      expect(
        SlipParseResult.isDuplicateSlip(
          txs,
          transRef: 'OTHERREF',
          amountSatang: 25000,
          transactionDate: DateTime(2026, 12, 18, 14, 0),
        ),
        isFalse,
      );
    });
  });

  group('GeminiSlipScannerService via Supabase Edge Function proxy', () {
    test('sends authenticated request to slip-scanner-proxy without client API key and parses result',
        () async {
      final imageBytes = Uint8List.fromList([1, 2, 3, 4]);
      final mockClient = MockClient((request) async {
        expect(
          request.url.toString(),
          'https://example.supabase.co/functions/v1/slip-scanner-proxy',
        );
        expect(request.headers['apikey'], 'test-anon-key');
        expect(request.headers['Authorization'], 'Bearer user-jwt-token');
        expect(request.headers['x-goog-api-key'], isNull);

        final reqBody = jsonDecode(request.body) as Map<String, dynamic>;
        expect(reqBody['image_base64'], base64Encode(imageBytes));
        expect(reqBody['mime_type'], 'image/jpeg');
        expect(reqBody['categories'], isA<List>());
        expect((reqBody['categories'] as List).first['id'], 'cat-food');

        final payload = {
          'output_text': jsonEncode({
            'is_bank_slip': true,
            'amount_thb': 185.50,
            'fee_thb': 0,
            'date_ce': '2026-12-18',
            'time_24h': '13:20',
            'sender_bank': 'K PLUS',
            'recipient_name': 'Café Amazon',
            'memo': 'Iced Latte',
            'trans_ref': '016352132012345',
            'transaction_type': 'expense',
            'suggested_category_id': 'cat-food',
            'confidence': 0.98,
          }),
          'model': 'gemini-4-hydrogen',
        };
        return http.Response(jsonEncode(payload), 200);
      });

      final service = GeminiSlipScannerService(
        httpClient: mockClient,
        supabaseProjectUrl: 'https://example.supabase.co/',
        supabaseAnonKey: 'test-anon-key',
        accessTokenProvider: () => 'user-jwt-token',
      );

      final result = await service.scanSlipImage(
        imageBytes: imageBytes,
        mimeType: 'image/jpeg',
        accounts: sampleAccounts,
        categories: sampleCategories,
      );

      expect(result.amountSatang, 18550);
      expect(result.feeSatang, 0);
      expect(result.senderBankId, 'kbank');
      expect(result.matchedAccountId, 'acc-kbank');
      expect(result.suggestedCategoryId, 'cat-food');
      expect(result.recipientName, 'Café Amazon');
      expect(result.transRef, '016352132012345');
      expect(result.transactionDate, DateTime(2026, 12, 18, 13, 20));
    });

    test('throws authRequired immediately without HTTP call when user is not signed in',
        () async {
      int httpCalls = 0;
      final service = GeminiSlipScannerService(
        httpClient: MockClient((_) async {
          httpCalls++;
          return http.Response('{}', 200);
        }),
        accessTokenProvider: () => null,
      );

      await expectLater(
        () => service.scanSlipImage(
          imageBytes: Uint8List.fromList([1, 2, 3]),
          mimeType: 'image/png',
          accounts: sampleAccounts,
          categories: sampleCategories,
        ),
        throwsA(
          predicate<SlipScanException>(
            (e) => e.code == SlipScanException.authRequired,
          ),
        ),
      );
      expect(httpCalls, 0);
    });

    test('maps proxy HTTP statuses, oversized images, and non-slip responses cleanly',
        () async {
      Future<void> expectError({
        required int statusCode,
        required String body,
        required String expectedCode,
      }) async {
        final svc = GeminiSlipScannerService(
          httpClient: MockClient((_) async => http.Response(body, statusCode)),
          accessTokenProvider: () => 'jwt-token',
        );
        await expectLater(
          () => svc.scanSlipImage(
            imageBytes: Uint8List.fromList([1, 2, 3]),
            mimeType: 'image/jpeg',
            accounts: sampleAccounts,
            categories: sampleCategories,
          ),
          throwsA(
            predicate<SlipScanException>((e) => e.code == expectedCode),
          ),
        );
      }

      // 401 -> authRequired
      await expectError(
        statusCode: 401,
        body: jsonEncode({'error_code': 'auth_required'}),
        expectedCode: SlipScanException.authRequired,
      );

      // 404 (not deployed) and 503 (secret missing) -> serviceUnavailable
      await expectError(
        statusCode: 404,
        body: 'Function not found',
        expectedCode: SlipScanException.serviceUnavailable,
      );
      await expectError(
        statusCode: 503,
        body: jsonEncode({'error_code': 'server_not_configured'}),
        expectedCode: SlipScanException.serviceUnavailable,
      );

      // 413 and oversized client image -> imageTooLarge
      await expectError(
        statusCode: 413,
        body: jsonEncode({'error_code': 'image_too_large'}),
        expectedCode: SlipScanException.imageTooLarge,
      );

      final oversizedSvc = GeminiSlipScannerService(
        httpClient: MockClient((_) async => http.Response('{}', 200)),
        accessTokenProvider: () => 'jwt-token',
      );
      await expectLater(
        () => oversizedSvc.scanSlipImage(
          imageBytes: Uint8List(GeminiSlipScannerService.maxImageBytes + 1),
          mimeType: 'image/jpeg',
          accounts: sampleAccounts,
          categories: sampleCategories,
        ),
        throwsA(
          predicate<SlipScanException>(
            (e) => e.code == SlipScanException.imageTooLarge,
          ),
        ),
      );

      // 429 -> quotaExceeded
      await expectError(
        statusCode: 429,
        body: jsonEncode({'error_code': 'quota_exceeded'}),
        expectedCode: SlipScanException.quotaExceeded,
      );

      // 502 upstream_error -> upstreamError (NOT networkError)
      await expectError(
        statusCode: 502,
        body: jsonEncode({
          'error_code': 'upstream_error',
          'error': 'Gemini response contained no output text',
        }),
        expectedCode: SlipScanException.upstreamError,
      );

      // is_bank_slip: false -> notASlip
      await expectError(
        statusCode: 200,
        body: jsonEncode({
          'output_text': jsonEncode({'is_bank_slip': false, 'amount_thb': 0}),
        }),
        expectedCode: SlipScanException.notASlip,
      );
    });

    test('extractOutputText parses May 2026 Interactions API steps format and ignores thoughts',
        () {
      final rawStepsResponse = jsonEncode({
        'id': 'int_abc123',
        'steps': [
          {
            'type': 'user_input',
            'content': [
              {'type': 'text', 'text': 'ignore user input'},
            ],
          },
          {
            'type': 'model_output',
            'content': [
              {'type': 'thought', 'text': 'internal reasoning'},
              {
                'type': 'text',
                'text': jsonEncode({
                  'is_bank_slip': true,
                  'amount_thb': 250.0,
                  'sender_bank': 'KBANK',
                }),
              },
            ],
          },
        ],
      });

      final extracted = GeminiSlipScannerService.extractOutputText(rawStepsResponse);
      final parsed = GeminiSlipScannerService.parseApiResponseJson(
        extracted,
        accounts: sampleAccounts,
        categories: sampleCategories,
      );
      expect(parsed.amountSatang, 25000);
      expect(parsed.matchedAccountId, 'acc-kbank');
    });
  });
}
