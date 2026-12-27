import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/database/app_database.dart';
import '../../../core/sync/supabase_config.dart';
import '../domain/slip_parse_result.dart';

/// Typed exception thrown by [GeminiSlipScannerService] for clear user messaging.
class SlipScanException implements Exception {
  static const String authRequired = 'auth_required';
  static const String serviceUnavailable = 'service_unavailable';
  static const String upstreamError = 'upstream_error';
  static const String imageTooLarge = 'image_too_large';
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

/// Calls the Supabase Edge Function (`slip-scanner-proxy`), which holds
/// `GEMINI_API_KEY` securely on the server and parses Thai bank transfer slips
/// via Gemini AI Vision without storing any API key on client devices.
class GeminiSlipScannerService {
  static const int maxImageBytes = 10 * 1024 * 1024;
  static const Duration _requestTimeout = Duration(seconds: 45);

  final http.Client _httpClient;
  final bool _ownsClient;
  final String _supabaseProjectUrl;
  final String _supabaseAnonKey;
  final FutureOr<String?> Function() _accessTokenProvider;

  GeminiSlipScannerService({
    http.Client? httpClient,
    String? supabaseProjectUrl,
    String? supabaseAnonKey,
    FutureOr<String?> Function()? accessTokenProvider,
  })  : _httpClient = httpClient ?? http.Client(),
        _ownsClient = httpClient == null,
        _supabaseProjectUrl =
            (supabaseProjectUrl ?? SupabaseConfig.projectUrl).replaceAll(RegExp(r'/+$'), ''),
        _supabaseAnonKey = supabaseAnonKey ?? SupabaseConfig.anonKey,
        _accessTokenProvider = accessTokenProvider ?? _defaultAccessToken;

  void dispose() {
    if (_ownsClient) {
      _httpClient.close();
    }
  }

  static Future<String?> _defaultAccessToken() async {
    try {
      return Supabase.instance.client.auth.currentSession?.accessToken;
    } catch (_) {
      return null;
    }
  }

  /// Scans [imageBytes] of a Thai bank transfer slip and matches account & category.
  Future<SlipParseResult> scanSlipImage({
    required Uint8List imageBytes,
    required String mimeType,
    required List<Account> accounts,
    required List<Category> categories,
  }) async {
    if (imageBytes.lengthInBytes > maxImageBytes) {
      throw const SlipScanException(
        SlipScanException.imageTooLarge,
        'Slip image exceeds 10 MB limit',
      );
    }

    final accessToken = (await _accessTokenProvider())?.trim();
    if (accessToken == null || accessToken.isEmpty) {
      throw const SlipScanException(
        SlipScanException.authRequired,
        'Sign in required to scan slips',
      );
    }

    final safeMime = mimeType.startsWith('image/') ? mimeType : 'image/jpeg';
    final activeCategories = categories
        .where((c) => c.deletedAt == null && c.isActive)
        .map(
          (c) => {
            'id': c.id,
            'name_th': c.nameTh,
            'name_en': c.nameEn,
            'type': c.categoryType,
          },
        )
        .toList();

    final uri = Uri.parse('$_supabaseProjectUrl/functions/v1/slip-scanner-proxy');
    late final http.Response response;
    try {
      response = await _httpClient
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'apikey': _supabaseAnonKey,
              'Authorization': 'Bearer $accessToken',
            },
            body: jsonEncode({
              'image_base64': base64Encode(imageBytes),
              'mime_type': safeMime,
              'categories': activeCategories,
            }),
          )
          .timeout(_requestTimeout);
    } catch (_) {
      throw const SlipScanException(
        SlipScanException.networkError,
        'Network error while calling slip-scanner-proxy',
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

  void _throwIfHttpError(http.Response response) {
    final status = response.statusCode;
    if (status >= 200 && status < 300) return;

    String? errorCode;
    String? detail;
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        errorCode = decoded['error_code']?.toString();
        detail = decoded['error']?.toString();
      }
    } catch (_) {}

    if (status == 401 || errorCode == 'auth_required') {
      throw SlipScanException(
        SlipScanException.authRequired,
        detail ?? 'Authentication required (HTTP $status)',
      );
    }
    if (status == 404 ||
        status == 503 ||
        errorCode == 'server_not_configured' ||
        errorCode == 'invalid_api_key') {
      throw SlipScanException(
        SlipScanException.serviceUnavailable,
        detail ?? 'Slip scanner service unavailable (HTTP $status)',
      );
    }
    if (status == 413 || errorCode == 'image_too_large') {
      throw SlipScanException(
        SlipScanException.imageTooLarge,
        detail ?? 'Slip image too large (HTTP $status)',
      );
    }
    if (status == 429 || errorCode == 'quota_exceeded') {
      throw SlipScanException(
        SlipScanException.quotaExceeded,
        detail ?? 'Rate limit or quota exceeded (HTTP 429)',
      );
    }
    if (status == 400 ||
        status >= 500 ||
        errorCode == 'upstream_error' ||
        errorCode == 'invalid_request') {
      throw SlipScanException(
        SlipScanException.upstreamError,
        detail ?? 'Slip scanner AI error (HTTP $status)',
      );
    }
    throw SlipScanException(
      SlipScanException.upstreamError,
      detail ?? 'Slip scanner proxy returned HTTP $status',
    );
  }

  /// Extracts JSON text from proxy response (`output_text`), modern Interactions
  /// `steps`, legacy `outputs`, or classic `candidates`.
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

      final steps = decoded['steps'];
      if (steps is List && steps.isNotEmpty) {
        for (int i = steps.length - 1; i >= 0; i--) {
          final step = steps[i];
          if (step is! Map) continue;
          if (step['type'] == 'user_input') continue;

          final content = step['content'];
          if (content is List) {
            for (int j = content.length - 1; j >= 0; j--) {
              final part = content[j];
              if (part is! Map || part['type'] == 'thought') continue;
              final t = part['text']?.toString().trim();
              if (t != null && t.isNotEmpty) return _stripCodeFences(t);
            }
          }

          if (step['type'] != 'thought' && step['text'] != null) {
            final t = step['text'].toString().trim();
            if (t.isNotEmpty) return _stripCodeFences(t);
          }
        }
      }

      final outputs = decoded['outputs'];
      if (outputs is List && outputs.isNotEmpty) {
        for (int i = outputs.length - 1; i >= 0; i--) {
          final item = outputs[i];
          if (item is Map &&
              item['type'] != 'thought' &&
              item['text'] != null) {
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
          for (int j = parts.length - 1; j >= 0; j--) {
            final part = parts[j];
            if (part is! Map || part['thought'] == true) continue;
            final t = part['text']?.toString().trim();
            if (t != null && t.isNotEmpty) return _stripCodeFences(t);
          }
        }
      }

      throw const FormatException('No text output found in response');
    } catch (e) {
      if (e is SlipScanException) rethrow;
      throw const SlipScanException(
        SlipScanException.parseError,
        'Failed to extract text from slip scanner response',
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
        'Invalid JSON returned by slip scanner',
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
}
