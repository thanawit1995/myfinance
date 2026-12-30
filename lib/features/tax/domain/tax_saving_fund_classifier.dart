import 'dart:convert';

/// Classifies Thai mutual fund assets as tax-saving funds (RMF, SSF, ThaiESG, ThaiESGX)
/// using explicit user configuration stored in `Asset.extraDetailsJson` first,
/// and falling back to safe metadata auto-detection for mutual funds.
class TaxSavingFundClassifier {
  static const String codeRmf = 'rmf';
  static const String codeSsf = 'ssf';
  static const String codeThaiEsg = 'thai_esg';
  static const String codeThaiEsgx = 'thai_esgx';
  static const String codeNone = 'none';

  static const Set<String> deductibleCodes = {
    codeRmf,
    codeSsf,
    codeThaiEsg,
    codeThaiEsgx,
  };

  static const Set<String> validExplicitValues = {
    codeRmf,
    codeSsf,
    codeThaiEsg,
    codeThaiEsgx,
    codeNone,
  };

  static final RegExp _thaiEsgxRegex = RegExp(
    r'THAI\s*-?\s*ESGX|TESGX|(?:^|[\s\-_(])ESGX(?:[\s\-_)]|$)',
    caseSensitive: false,
  );

  static final RegExp _thaiEsgRegex = RegExp(
    r'THAI\s*-?\s*ESG|(?:^|[\s\-_(])T?ESG(?:[\s\-_)]|$)',
    caseSensitive: false,
  );

  static final RegExp _rmfRegex = RegExp(
    r'(?:^|[\s\-_(])RMF(?:[\s\-_)]|$)|[A-Z0-9]RMF(?:[\s\-_)]|$)|^SCBRM[A-Z0-9&\-]+',
    caseSensitive: false,
  );

  static final RegExp _ssfRegex = RegExp(
    r'(?:^|[\s\-_(])SSFX?(?:[\s\-_)]|$)|[A-Z0-9]-?SSFX?(?:[\s\-_)]|$)',
    caseSensitive: false,
  );

  /// Reads an explicit `taxDeductionType` stored inside [extraDetailsJson].
  /// Returns one of `'rmf'`, `'ssf'`, `'thai_esg'`, `'thai_esgx'`, `'none'`, or `null` (auto).
  static String? readExplicitType(String? extraDetailsJson) {
    if (extraDetailsJson == null || extraDetailsJson.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(extraDetailsJson);
      if (decoded is Map<String, dynamic>) {
        final raw = decoded['taxDeductionType']?.toString().trim().toLowerCase();
        if (raw != null && validExplicitValues.contains(raw)) {
          return raw;
        }
      }
    } catch (_) {}
    return null;
  }

  /// Merges or removes `taxDeductionType` inside [existingJson] while preserving all other keys.
  static String mergeTaxDeductionTypeIntoExtraJson(String? existingJson, String? type) {
    final map = <String, dynamic>{};
    if (existingJson != null && existingJson.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(existingJson);
        if (decoded is Map<String, dynamic>) {
          map.addAll(decoded);
        }
      } catch (_) {}
    }

    final normalized = type?.trim().toLowerCase();
    if (normalized != null && validExplicitValues.contains(normalized)) {
      map['taxDeductionType'] = normalized;
    } else {
      map.remove('taxDeductionType');
    }

    return jsonEncode(map);
  }

  /// Auto-detects tax-saving fund category from symbol, name, and note.
  /// Only mutual funds (`assetType == 'mutual_fund'`) are auto-detected.
  static String? detectFromMetadata({
    required String assetType,
    required String symbol,
    required String name,
    String? note,
  }) {
    if (assetType != 'mutual_fund') return null;

    final sym = symbol.trim();
    final combined = '$sym ${name.trim()} ${note?.trim() ?? ''}'.trim();
    if (combined.isEmpty) return null;

    // 1. Check ThaiESGX BEFORE ThaiESG so ESGX is never misclassified as ESG.
    if (_thaiEsgxRegex.hasMatch(combined) || combined.contains('เพื่อความยั่งยืนแบบพิเศษ')) {
      return codeThaiEsgx;
    }

    // 2. ThaiESG
    if (_thaiEsgRegex.hasMatch(combined) || combined.contains('ไทยเพื่อความยั่งยืน')) {
      return codeThaiEsg;
    }

    // 3. RMF (handles e.g. K-GOLD-RMF, B-INNOTECHRMF, SCBRMS&P500, SCBRM4, Thai name)
    if (_rmfRegex.hasMatch(sym) || _rmfRegex.hasMatch(combined) || combined.contains('เพื่อการเลี้ยงชีพ')) {
      return codeRmf;
    }

    // 4. SSF / SSFX
    if (_ssfRegex.hasMatch(sym) || _ssfRegex.hasMatch(combined) || combined.contains('เพื่อการออม')) {
      return codeSsf;
    }

    return null;
  }

  /// Returns the effective tax deduction code (`'rmf'`, `'ssf'`, `'thai_esg'`, `'thai_esgx'`),
  /// or `null` if the asset is not tax-deductible.
  static String? classifyAsset({
    required String assetType,
    required String symbol,
    required String name,
    String? note,
    String? extraDetailsJson,
  }) {
    final explicit = readExplicitType(extraDetailsJson);
    if (explicit != null) {
      return explicit == codeNone ? null : explicit;
    }
    return detectFromMetadata(
      assetType: assetType,
      symbol: symbol,
      name: name,
      note: note,
    );
  }

  static String shortBadgeForCode(String code) {
    switch (code) {
      case codeRmf:
        return 'RMF';
      case codeThaiEsg:
        return 'ThaiESG';
      case codeThaiEsgx:
        return 'ThaiESGX';
      case codeSsf:
        return 'SSF';
      default:
        return code.toUpperCase();
    }
  }

  static String labelForCode(String code, {bool isThai = true}) {
    switch (code) {
      case codeRmf:
        return isThai ? 'กองทุน RMF' : 'RMF Fund';
      case codeThaiEsg:
        return isThai ? 'กองทุน ThaiESG' : 'ThaiESG Fund';
      case codeThaiEsgx:
        return isThai ? 'กองทุน ThaiESGX' : 'ThaiESGX Fund';
      case codeSsf:
        return isThai ? 'กองทุน SSF' : 'SSF Fund';
      default:
        return code;
    }
  }
}
