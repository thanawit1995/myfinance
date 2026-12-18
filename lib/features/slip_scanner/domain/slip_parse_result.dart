import 'package:decimal/decimal.dart';
import '../../../core/catalog/bank_catalog.dart';
import '../../../core/database/app_database.dart';

/// Parsed result of a Thai bank transfer slip returned by Gemini Vision.
/// All monetary fields are strictly integer satang (`int`).
class SlipParseResult {
  final int amountSatang;
  final int feeSatang;
  final String currencyCode;
  final DateTime? transactionDate;
  final String? senderBankId;
  final String? senderBankName;
  final String? recipientName;
  final String? memo;
  final String? transRef;
  final String transactionType; // expense, income, transfer
  final String? suggestedCategoryId;
  final String? matchedAccountId;
  final double confidence;

  const SlipParseResult({
    required this.amountSatang,
    this.feeSatang = 0,
    this.currencyCode = 'THB',
    this.transactionDate,
    this.senderBankId,
    this.senderBankName,
    this.recipientName,
    this.memo,
    this.transRef,
    this.transactionType = 'expense',
    this.suggestedCategoryId,
    this.matchedAccountId,
    this.confidence = 0.0,
  });

  SlipParseResult copyWith({
    int? amountSatang,
    int? feeSatang,
    String? currencyCode,
    DateTime? transactionDate,
    String? senderBankId,
    String? senderBankName,
    String? recipientName,
    String? memo,
    String? transRef,
    String? transactionType,
    String? suggestedCategoryId,
    String? matchedAccountId,
    double? confidence,
  }) {
    return SlipParseResult(
      amountSatang: amountSatang ?? this.amountSatang,
      feeSatang: feeSatang ?? this.feeSatang,
      currencyCode: currencyCode ?? this.currencyCode,
      transactionDate: transactionDate ?? this.transactionDate,
      senderBankId: senderBankId ?? this.senderBankId,
      senderBankName: senderBankName ?? this.senderBankName,
      recipientName: recipientName ?? this.recipientName,
      memo: memo ?? this.memo,
      transRef: transRef ?? this.transRef,
      transactionType: transactionType ?? this.transactionType,
      suggestedCategoryId: suggestedCategoryId ?? this.suggestedCategoryId,
      matchedAccountId: matchedAccountId ?? this.matchedAccountId,
      confidence: confidence ?? this.confidence,
    );
  }

  static final Decimal _hundred = Decimal.fromInt(100);

  /// Parses raw numeric/string monetary input into integer satang using [Decimal].
  static int parseMoneyToSatang(dynamic raw) {
    if (raw == null) return 0;
    if (raw is int) return raw > 0 ? raw * 100 : 0;
    final cleaned = raw
        .toString()
        .replaceAll(',', '')
        .replaceAll('฿', '')
        .replaceAll('THB', '')
        .replaceAll('บาท', '')
        .trim();
    if (cleaned.isEmpty) return 0;
    final parsed = Decimal.tryParse(cleaned);
    if (parsed == null || parsed <= Decimal.zero) return 0;
    return (parsed * _hundred).round().toBigInt().toInt();
  }

  /// Parses slip CE/BE date (`YYYY-MM-DD`) and 24h time (`HH:mm`) into local [DateTime].
  static DateTime? parseSlipDateTime(String? dateStr, String? timeStr) {
    if (dateStr == null || dateStr.trim().isEmpty) return null;
    final dateMatch = RegExp(r'(\d{4})[-/](\d{1,2})[-/](\d{1,2})')
        .firstMatch(dateStr.trim());
    if (dateMatch == null) return null;

    var year = int.tryParse(dateMatch.group(1)!) ?? 0;
    final month = int.tryParse(dateMatch.group(2)!) ?? 0;
    final day = int.tryParse(dateMatch.group(3)!) ?? 0;
    if (year >= 2400) year -= 543; // Convert BE to CE if model emits BE
    if (year < 2000 || month < 1 || month > 12 || day < 1 || day > 31) {
      return null;
    }

    int hour = 12;
    int minute = 0;
    if (timeStr != null && timeStr.trim().isNotEmpty) {
      final timeMatch =
          RegExp(r'(\d{1,2})[:.](\d{2})').firstMatch(timeStr.trim());
      if (timeMatch != null) {
        hour = (int.tryParse(timeMatch.group(1)!) ?? 12).clamp(0, 23);
        minute = (int.tryParse(timeMatch.group(2)!) ?? 0).clamp(0, 59);
      }
    }

    return DateTime(year, month, day, hour, minute);
  }

  /// Normalizes BoT bank codes or Thai/English bank names into [BankCatalog] IDs.
  static String? normalizeBankId(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final lower = raw.trim().toLowerCase();

    const codeMap = <String, String>{
      '002': 'bbl',
      '004': 'kbank',
      '011': 'ttb',
      '014': 'scb',
      '022': 'cimb',
      '024': 'uob',
      '025': 'bay',
      '030': 'gsb',
      '033': 'ghb',
      '034': 'ktb',
      '067': 'tisco',
      '069': 'kkp',
      '073': 'lhbank',
    };
    if (codeMap.containsKey(lower)) return codeMap[lower];

    if (lower.contains('kbank') ||
        lower.contains('k plus') ||
        lower.contains('kplus') ||
        lower.contains('kasikorn') ||
        lower.contains('กสิกร')) {
      return 'kbank';
    }
    if (lower.contains('scb') ||
        lower.contains('siam commercial') ||
        lower.contains('ไทยพาณิชย์')) {
      return 'scb';
    }
    if (lower.contains('ktb') ||
        lower.contains('krungthai') ||
        lower.contains('krung thai') ||
        lower.contains('กรุงไทย') ||
        lower.contains('เป๋าตัง')) {
      return 'ktb';
    }
    if (lower.contains('bbl') ||
        lower.contains('bangkok bank') ||
        lower.contains('bualuang') ||
        lower.contains('กรุงเทพ') ||
        lower.contains('บัวหลวง')) {
      return 'bbl';
    }
    if (lower.contains('bay') ||
        lower.contains('krungsri') ||
        lower.contains('ayudhya') ||
        lower.contains('kept') ||
        lower.contains('kma') ||
        lower.contains('กรุงศรี')) {
      return 'bay';
    }
    if (lower.contains('ttb') ||
        lower.contains('tmb') ||
        lower.contains('thanachart') ||
        lower.contains('ทีทีบี') ||
        lower.contains('ทหารไทย')) {
      return 'ttb';
    }
    if (lower.contains('gsb') ||
        lower.contains('mymo') ||
        lower.contains('ออมสิน')) {
      return 'gsb';
    }
    if (lower.contains('baac') || lower.contains('ธ.ก.ส') || lower.contains('ธกส')) {
      return 'baac';
    }
    if (lower.contains('ghb') || lower.contains('ธอส')) {
      return 'ghb';
    }
    if (lower.contains('kkp') ||
        lower.contains('kiatnakin') ||
        lower.contains('dime') ||
        lower.contains('เกียรตินาคิน')) {
      return 'kkp';
    }
    if (lower.contains('uob') || lower.contains('ยูโอบี')) {
      return 'uob';
    }
    if (lower.contains('cimb') || lower.contains('ซีไอเอ็มบี')) {
      return 'cimb';
    }
    if (lower.contains('lh') ||
        lower.contains('land and houses') ||
        lower.contains('แอล เอช')) {
      return 'lhbank';
    }
    if (lower.contains('tisco') || lower.contains('ทิสโก้')) {
      return 'tisco';
    }
    if (lower.contains('truemoney') ||
        lower.contains('true money') ||
        lower.contains('tmn') ||
        lower.contains('ทรูมันนี่')) {
      return 'truemoney';
    }
    return null;
  }

  /// Matches the normalized bank ID to the user's active bank/wallet account.
  static Account? matchSourceAccount(
    List<Account> accounts,
    String? normalizedBankId,
  ) {
    if (normalizedBankId == null || normalizedBankId.isEmpty) return null;
    final active = accounts.where((a) => a.deletedAt == null && a.isActive).toList();
    if (active.isEmpty) return null;

    // 1. Exact icon match (`bank:kbank`, etc.)
    final expectedIcon = BankCatalog.iconKey(normalizedBankId);
    final iconMatches = active.where((a) => a.icon == expectedIcon).toList();
    if (iconMatches.isNotEmpty) {
      return iconMatches.where((a) => a.isDefault).firstOrNull ??
          iconMatches.first;
    }

    // 2. Name keyword match from BankCatalog
    final preset = BankCatalog.findById(normalizedBankId);
    if (preset != null) {
      final tokens = <String>{
        preset.id.toLowerCase(),
        preset.shortCode.toLowerCase(),
        ...preset.keywords.map((k) => k.toLowerCase()),
      };
      final nameMatches = active.where((a) {
        final accName = a.name.toLowerCase();
        return tokens.any((tok) => tok.length >= 2 && accName.contains(tok));
      }).toList();
      if (nameMatches.isNotEmpty) {
        return nameMatches.where((a) => a.isDefault).firstOrNull ??
            nameMatches.first;
      }
    }
    return null;
  }

  static String buildSuggestedNote(SlipParseResult result) {
    final rec = result.recipientName?.trim() ?? '';
    final memo = result.memo?.trim() ?? '';
    if (rec.isNotEmpty && memo.isNotEmpty && rec != memo) {
      return '$rec — $memo';
    }
    if (rec.isNotEmpty) return rec;
    if (memo.isNotEmpty) return memo;
    if (result.senderBankName != null && result.senderBankName!.isNotEmpty) {
      return result.senderBankName!;
    }
    return '';
  }

  static String? buildSlipRefTag(String? transRef) {
    if (transRef == null || transRef.trim().isEmpty) return null;
    final cleaned = transRef.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '');
    if (cleaned.isEmpty) return null;
    final capped = cleaned.length > 48 ? cleaned.substring(0, 48) : cleaned;
    return 'slip_ref:$capped';
  }

  /// Checks whether a scanned slip likely duplicates a recent recorded transaction.
  static bool isDuplicateSlip(
    List<Transaction> recentTxs, {
    String? transRef,
    required int amountSatang,
    DateTime? transactionDate,
  }) {
    final refTag = buildSlipRefTag(transRef);
    for (final tx in recentTxs) {
      if (tx.deletedAt != null) continue;
      if (refTag != null && tx.tag != null && tx.tag!.contains(refTag)) {
        return true;
      }
      if (amountSatang > 0 &&
          transactionDate != null &&
          tx.amountOriginalSatang == amountSatang) {
        final diffSeconds =
            tx.transactionDate.toLocal().difference(transactionDate).inSeconds.abs();
        if (diffSeconds <= 120) {
          return true;
        }
      }
    }
    return false;
  }
}
