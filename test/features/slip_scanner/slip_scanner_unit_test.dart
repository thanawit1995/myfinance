import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:myfinance/core/database/app_database.dart';
import 'package:myfinance/features/slip_scanner/data/gemini_slip_config.dart';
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

  group('GeminiSlipScannerService with mock HTTP client', () {
    test('parses Thai slip JSON from Interactions API output_text', () async {
      final mockClient = MockClient((request) async {
        expect(request.headers['x-goog-api-key'], 'test-api-key');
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
        };
        return http.Response(jsonEncode(payload), 200);
      });

      final service = GeminiSlipScannerService(
        httpClient: mockClient,
        config: const GeminiSlipConfig(),
      );

      final result = await service.scanSlipImage(
        imageBytes: Uint8List.fromList([1, 2, 3, 4]),
        mimeType: 'image/jpeg',
        accounts: sampleAccounts,
        categories: sampleCategories,
        apiKeyOverride: 'test-api-key',
        modelOverride: 'gemini-4-hydrogen',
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

    test('falls back to gemini-3.5-flash-lite on HTTP 404 and maps error codes', () async {
      int calls = 0;
      final fallbackClient = MockClient((request) async {
        calls++;
        if (calls == 1) {
          return http.Response('Model not found', 404);
        }
        final decoded = jsonDecode(request.body) as Map<String, dynamic>;
        expect(decoded['model'], 'gemini-3.5-flash-lite');
        return http.Response(
          jsonEncode({
            'outputs': [
              {
                'type': 'text',
                'text': jsonEncode({
                  'is_bank_slip': true,
                  'amount_thb': 300,
                  'sender_bank': 'SCB',
                }),
              },
            ],
          }),
          200,
        );
      });

      final service = GeminiSlipScannerService(httpClient: fallbackClient);
      final res = await service.scanSlipImage(
        imageBytes: Uint8List.fromList([1, 2, 3]),
        mimeType: 'image/png',
        accounts: sampleAccounts,
        categories: sampleCategories,
        apiKeyOverride: 'test-key',
        modelOverride: 'gemini-4-hydrogen',
      );
      expect(calls, 2);
      expect(res.amountSatang, 30000);
      expect(res.matchedAccountId, 'acc-scb');

      // Verify 401 maps to invalidApiKey
      final authFailService = GeminiSlipScannerService(
        httpClient: MockClient((_) async => http.Response('Unauthorized', 401)),
      );
      await expectLater(
        () => authFailService.scanSlipImage(
          imageBytes: Uint8List.fromList([1]),
          mimeType: 'image/jpeg',
          accounts: sampleAccounts,
          categories: sampleCategories,
          apiKeyOverride: 'bad-key',
          modelOverride: 'gemini-4-hydrogen',
        ),
        throwsA(
          predicate<SlipScanException>(
            (e) => e.code == SlipScanException.invalidApiKey,
          ),
        ),
      );

      // Verify non-slip maps to notASlip
      final nonSlipService = GeminiSlipScannerService(
        httpClient: MockClient(
          (_) async => http.Response(
            jsonEncode({
              'output_text': jsonEncode({'is_bank_slip': false, 'amount_thb': 0}),
            }),
            200,
          ),
        ),
      );
      await expectLater(
        () => nonSlipService.scanSlipImage(
          imageBytes: Uint8List.fromList([1]),
          mimeType: 'image/jpeg',
          accounts: sampleAccounts,
          categories: sampleCategories,
          apiKeyOverride: 'valid-key',
          modelOverride: 'gemini-4-hydrogen',
        ),
        throwsA(
          predicate<SlipScanException>(
            (e) => e.code == SlipScanException.notASlip,
          ),
        ),
      );
    });
  });
}
