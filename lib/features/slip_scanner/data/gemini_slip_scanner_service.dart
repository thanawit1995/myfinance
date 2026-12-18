import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import '../../../core/database/app_database.dart';
import '../domain/slip_parse_result.dart';
import 'gemini_slip_config.dart';

/// Typed exception thrown by [GeminiSlipScannerService] for clear user messaging.
class SlipScanException implements Exception {
  static const String missingApiKey = 'missing_api_key';
  static const String invalidApiKey = 'invalid_api_key';
  static const String quotaExceeded = 'quota_exceeded';
  static const String networkError = 'network_error';
  static const String parseError = 'parse_error';
  static const String notASlip = 'not_a_slip';

  final String code;
  final String message;

  const SlipScanException(this.code, this.message);

  @override
  String toString() => 'SlipScanException($code): $message';
}

/// Calls the Gemini Interactions API (`v1beta/interactions`) with inline image
/// bytes and strict JSON schema output to extract fields from Thai bank slips.
class GeminiSlipScannerService {
  static const String _interactionsEndpoint =
      'https://generativelanguage.googleapis.com/v1beta/interactions';
  static const String _fallbackModel = 'gemini-3.5-flash-lite';

  final http.Client _httpClient;
  final GeminiSlipConfig _config;

  GeminiSlipScannerService({
    http.Client? httpClient,
    GeminiSlipConfig? config,
  })  : _httpClient = httpClient ?? http.Client(),
        _config = config ?? const GeminiSlipConfig();

  /// Scans [imageBytes] of a Thai bank transfer slip and matches account & category.
  Future<SlipParseResult> scanSlipImage({
    required Uint8List imageBytes,
    required String mimeType,
    required List<Account> accounts,
    required List<Category> categories,
    String? apiKeyOverride,
    String? modelOverride,
  }) async {
    final apiKey = (apiKeyOverride ?? await _config.loadApiKey())?.trim();
    if (apiKey == null || apiKey.isEmpty) {
      throw const SlipScanException(
        SlipScanException.missingApiKey,
        'Gemini API Key is not configured',
      );
    }

    final primaryModel = modelOverride ?? await _config.loadModel();
    final prompt = _buildSlipPrompt(categories);
    final safeMime = mimeType.startsWith('image/') ? mimeType : 'image/jpeg';
    final b64Image = base64Encode(imageBytes);

    http.Response response = await _postInteraction(
      apiKey: apiKey,
      model: primaryModel,
      input: [
        {'type': 'text', 'text': prompt},
        {'type': 'image', 'data': b64Image, 'mime_type': safeMime},
      ],
      responseFormat: _slipResponseFormat(),
    );

    if (response.statusCode == 404 && primaryModel != _fallbackModel) {
      response = await _postInteraction(
        apiKey: apiKey,
        model: _fallbackModel,
        input: [
          {'type': 'text', 'text': prompt},
          {'type': 'image', 'data': b64Image, 'mime_type': safeMime},
        ],
        responseFormat: _slipResponseFormat(),
      );
    }

    _throwIfHttpError(response);

    final outputText = extractOutputText(response.body);
    return parseApiResponseJson(
      outputText,
      accounts: accounts,
      categories: categories,
    );
  }

  /// Verifies that [apiKey] can authenticate with Gemini API.
  Future<void> testConnection({
    required String apiKey,
    String? model,
  }) async {
    final trimmed = apiKey.trim();
    if (trimmed.isEmpty) {
      throw const SlipScanException(
        SlipScanException.missingApiKey,
        'API key is empty',
      );
    }
    final targetModel = model ?? await _config.loadModel();
    http.Response response = await _postInteraction(
      apiKey: trimmed,
      model: targetModel,
      input: 'Reply with OK',
    );
    if (response.statusCode == 404 && targetModel != _fallbackModel) {
      response = await _postInteraction(
        apiKey: trimmed,
        model: _fallbackModel,
        input: 'Reply with OK',
      );
    }
    _throwIfHttpError(response);
  }

  Future<http.Response> _postInteraction({
    required String apiKey,
    required String model,
    required dynamic input,
    Map<String, dynamic>? responseFormat,
  }) async {
    final body = <String, dynamic>{
      'model': model,
      'input': input,
      'response_format': ?responseFormat,
    };

    try {
      return await _httpClient
          .post(
            Uri.parse(_interactionsEndpoint),
            headers: {
              'x-goog-api-key': apiKey,
              'Content-Type': 'application/json',
              'Api-Revision': '2026-05-20',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 30));
    } catch (e) {
      throw SlipScanException(
        SlipScanException.networkError,
        'Network error while calling Gemini API',
      );
    }
  }

  void _throwIfHttpError(http.Response response) {
    final status = response.statusCode;
    if (status >= 200 && status < 300) return;
    if (status == 400 || status == 401 || status == 403) {
      throw SlipScanException(
        SlipScanException.invalidApiKey,
        'Authentication failed (HTTP $status)',
      );
    }
    if (status == 429) {
      throw const SlipScanException(
        SlipScanException.quotaExceeded,
        'Rate limit or quota exceeded (HTTP 429)',
      );
    }
    throw SlipScanException(
      SlipScanException.networkError,
      'Gemini API returned HTTP $status',
    );
  }

  /// Extracts JSON text from either Interactions API or fallback structures.
  static String extractOutputText(String responseBody) {
    try {
      final decoded = jsonDecode(responseBody);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Root JSON is not an object');
      }

      final direct = decoded['output_text']?.toString();
      if (direct != null && direct.trim().isNotEmpty) {
        return _stripCodeFences(direct);
      }

      final outputs = decoded['outputs'];
      if (outputs is List && outputs.isNotEmpty) {
        for (int i = outputs.length - 1; i >= 0; i--) {
          final item = outputs[i];
          if (item is Map && item['text'] != null) {
            final t = item['text'].toString().trim();
            if (t.isNotEmpty) return _stripCodeFences(t);
          }
        }
      }

      final candidates = decoded['candidates'];
      if (candidates is List && candidates.isNotEmpty) {
        final content = candidates.first['content'];
        final parts = content is Map ? content['parts'] : null;
        if (parts is List && parts.isNotEmpty) {
          final t = parts.first['text']?.toString().trim();
          if (t != null && t.isNotEmpty) return _stripCodeFences(t);
        }
      }

      throw const FormatException('No text output found in response');
    } catch (e) {
      if (e is SlipScanException) rethrow;
      throw const SlipScanException(
        SlipScanException.parseError,
        'Failed to extract text from Gemini response',
      );
    }
  }

  static String _stripCodeFences(String raw) {
    var s = raw.trim();
    if (s.startsWith('```')) {
      s = s.replaceFirst(RegExp(r'^```[a-zA-Z]*\s*'), '');
      s = s.replaceFirst(RegExp(r'\s*```$'), '');
    }
    return s.trim();
  }

  /// Parses structured JSON output from Gemini into a validated [SlipParseResult].
  static SlipParseResult parseApiResponseJson(
    String jsonText, {
    required List<Account> accounts,
    required List<Category> categories,
  }) {
    final Map<String, dynamic> data;
    try {
      final decoded = jsonDecode(_stripCodeFences(jsonText));
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Parsed slip output is not a JSON object');
      }
      data = decoded;
    } catch (_) {
      throw const SlipScanException(
        SlipScanException.parseError,
        'Invalid JSON returned by Gemini',
      );
    }

    final isSlip = data['is_bank_slip'];
    final amountSatang = SlipParseResult.parseMoneyToSatang(data['amount_thb']);
    if (isSlip == false || amountSatang <= 0) {
      throw const SlipScanException(
        SlipScanException.notASlip,
        'Image is not a valid Thai bank transfer slip or amount is zero',
      );
    }

    final feeSatang = SlipParseResult.parseMoneyToSatang(data['fee_thb']);
    final dateStr = data['date_ce']?.toString();
    final timeStr = data['time_24h']?.toString();
    final txDate = SlipParseResult.parseSlipDateTime(dateStr, timeStr);

    final rawBank = data['sender_bank']?.toString();
    final normalizedBankId = SlipParseResult.normalizeBankId(rawBank);
    final matchedAccount =
        SlipParseResult.matchSourceAccount(accounts, normalizedBankId);

    final rawCatId = data['suggested_category_id']?.toString();
    final activeCategoryIds = {
      for (final c in categories)
        if (c.deletedAt == null && c.isActive) c.id,
    };
    final validCategoryId =
        (rawCatId != null && activeCategoryIds.contains(rawCatId))
            ? rawCatId
            : null;

    final rawType = (data['transaction_type']?.toString() ?? 'expense').trim();
    final safeType =
        (rawType == 'income' || rawType == 'transfer' || rawType == 'expense')
            ? rawType
            : 'expense';

    final confRaw = data['confidence'];
    final confidence = confRaw is num
        ? confRaw.toDouble().clamp(0.0, 1.0)
        : (double.tryParse(confRaw?.toString() ?? '') ?? 0.9).clamp(0.0, 1.0);

    return SlipParseResult(
      amountSatang: amountSatang,
      feeSatang: feeSatang,
      currencyCode: 'THB',
      transactionDate: txDate,
      senderBankId: normalizedBankId,
      senderBankName: rawBank?.trim(),
      recipientName: data['recipient_name']?.toString().trim(),
      memo: data['memo']?.toString().trim(),
      transRef: data['trans_ref']?.toString().trim(),
      transactionType: safeType,
      suggestedCategoryId: validCategoryId,
      matchedAccountId: matchedAccount?.id,
      confidence: confidence,
    );
  }

  static String _buildSlipPrompt(List<Category> categories) {
    final activeCats = categories
        .where((c) => c.deletedAt == null && c.isActive)
        .map((c) => '${c.id}:${c.nameTh}(${c.nameEn})[${c.categoryType}]')
        .join(', ');

    return '''You are a precise Thai bank transfer slip parser (K PLUS, SCB EASY, Krungthai NEXT, Bualuang, KMA/Kept, ttb touch, MyMo, TrueMoney, PromptPay).
Read the attached image and extract exact details into JSON:
- is_bank_slip: true if this is a Thai bank/wallet transfer or payment slip, false otherwise.
- amount_thb: numeric transfer amount in THB (e.g., 450.50). Never include currency symbols.
- fee_thb: numeric fee in THB (0 if free/0.00).
- date_ce: date in Christian Era YYYY-MM-DD (if slip shows Thai Buddhist Era like 2569 or 69, convert to CE like 2026).
- time_24h: 24-hour time HH:mm.
- sender_bank: sender/source bank name or short code (e.g., KBANK, SCB, KTB, BBL, BAY, ttb, GSB, TrueMoney).
- recipient_name: recipient merchant, PromptPay name, or receiver name in Thai/English.
- memo: user note / description written on the slip if any, otherwise empty string.
- trans_ref: transaction reference number printed on the slip if visible, otherwise empty string.
- transaction_type: "expense" (default for payment/transfer out), "income" (if clearly money received), or "transfer" (if transferring to own savings).
- suggested_category_id: pick the single best matching category ID from this list: [$activeCats], or empty string if unsure.
- confidence: number between 0 and 1.''';
  }

  static Map<String, dynamic> _slipResponseFormat() {
    return {
      'type': 'text',
      'mime_type': 'application/json',
      'schema': {
        'type': 'object',
        'properties': {
          'is_bank_slip': {'type': 'boolean'},
          'amount_thb': {'type': 'number'},
          'fee_thb': {'type': 'number'},
          'date_ce': {'type': 'string'},
          'time_24h': {'type': 'string'},
          'sender_bank': {'type': 'string'},
          'recipient_name': {'type': 'string'},
          'memo': {'type': 'string'},
          'trans_ref': {'type': 'string'},
          'transaction_type': {'type': 'string'},
          'suggested_category_id': {'type': 'string'},
          'confidence': {'type': 'number'},
        },
        'required': ['is_bank_slip', 'amount_thb'],
      },
    };
  }
}
