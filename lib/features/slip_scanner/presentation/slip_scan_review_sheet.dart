import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/vault_theme.dart';
import '../../../../core/widgets/adaptive_form_modal.dart';
import '../../../../core/widgets/category_name_helper.dart';
import '../../../../l10n/app_localizations.dart';
import '../data/gemini_slip_scanner_service.dart';
import '../domain/slip_parse_result.dart';
import 'slip_scanner_settings_screen.dart';

/// Adaptive modal sheet/dialog that scans a Thai bank transfer slip image
/// via Gemini AI Vision, checks for potential duplicates, displays extracted
/// fields with a thumbnail preview, and returns the [SlipParseResult] on confirm.
class SlipScanReviewSheet extends ConsumerStatefulWidget {
  final Uint8List imageBytes;
  final String mimeType;
  final GeminiSlipScannerService? scannerService;
  final bool isBottomSheet;

  const SlipScanReviewSheet({
    super.key,
    required this.imageBytes,
    required this.mimeType,
    this.scannerService,
    this.isBottomSheet = true,
  });

  static Future<SlipParseResult?> show(
    BuildContext context, {
    required Uint8List imageBytes,
    required String mimeType,
    GeminiSlipScannerService? scannerService,
  }) {
    return showAdaptiveFormModal<SlipParseResult>(
      context: context,
      builder: (context, isBottomSheet) => SlipScanReviewSheet(
        imageBytes: imageBytes,
        mimeType: mimeType,
        scannerService: scannerService,
        isBottomSheet: isBottomSheet,
      ),
    );
  }

  @override
  ConsumerState<SlipScanReviewSheet> createState() =>
      _SlipScanReviewSheetState();
}

class _SlipScanReviewSheetState extends ConsumerState<SlipScanReviewSheet> {
  late final GeminiSlipScannerService _scanner;

  bool _isScanning = true;
  bool _isMissingKey = false;
  bool _isDuplicate = false;
  String? _errorCode;
  SlipParseResult? _result;
  Map<String, Account> _accountsMap = {};
  Map<String, Category> _categoriesMap = {};

  @override
  void initState() {
    super.initState();
    _scanner = widget.scannerService ?? GeminiSlipScannerService();
    _runScan();
  }

  Future<void> _runScan() async {
    setState(() {
      _isScanning = true;
      _isMissingKey = false;
      _errorCode = null;
      _result = null;
      _isDuplicate = false;
    });

    try {
      final accounts = await ref.read(accountsDaoProvider).getActiveAccounts();
      final categories = await ref.read(categoriesDaoProvider).getAllCategories();
      final recentTxs = await ref
          .read(transactionsDaoProvider)
          .getRecentTransactions(limit: 80);

      final parsed = await _scanner.scanSlipImage(
        imageBytes: widget.imageBytes,
        mimeType: widget.mimeType,
        accounts: accounts,
        categories: categories,
      );

      final dup = SlipParseResult.isDuplicateSlip(
        recentTxs,
        transRef: parsed.transRef,
        amountSatang: parsed.amountSatang,
        transactionDate: parsed.transactionDate,
      );

      if (!mounted) return;
      setState(() {
        _accountsMap = {for (final a in accounts) a.id: a};
        _categoriesMap = {for (final c in categories) c.id: c};
        _result = parsed;
        _isDuplicate = dup;
        _isScanning = false;
      });
    } on SlipScanException catch (e) {
      if (!mounted) return;
      setState(() {
        _isScanning = false;
        _isMissingKey = e.code == SlipScanException.missingApiKey;
        _errorCode = e.code;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isScanning = false;
        _errorCode = SlipScanException.networkError;
      });
    }
  }

  Future<void> _openSettingsAndRetry() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const SlipScannerSettingsScreen()),
    );
    if (mounted) {
      _runScan();
    }
  }

  String _resolveErrorMessage(AppLocalizations l10n) {
    switch (_errorCode) {
      case SlipScanException.invalidApiKey:
        return l10n.slipScannerErrorInvalidKey;
      case SlipScanException.quotaExceeded:
        return l10n.slipScannerErrorQuota;
      case SlipScanException.notASlip:
        return l10n.slipScannerErrorNotSlip;
      default:
        return l10n.slipScannerErrorNetwork;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final accent = VaultTheme.accent(context);
    final border = VaultTheme.border(context);
    final isDark = VaultTheme.isDark(context);

    return AdaptiveFormModalShell(
      isBottomSheet: widget.isBottomSheet,
      title: l10n.slipScannerReviewTitle,
      maxDialogWidth: 520,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Slip thumbnail preview
          Container(
            height: 150,
            decoration: BoxDecoration(
              color: VaultTheme.background(context),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: border),
            ),
            clipBehavior: Clip.antiAlias,
            child: Image.memory(
              widget.imageBytes,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => Center(
                child: Icon(
                  Icons.receipt_long_outlined,
                  size: 42,
                  color: VaultTheme.mutedText(context),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),

          if (_isScanning) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Column(
                children: [
                  CircularProgressIndicator(color: accent),
                  const SizedBox(height: 12),
                  Text(
                    l10n.slipScannerScanning,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: VaultTheme.secondaryText(context),
                    ),
                  ),
                ],
              ),
            ),
          ] else if (_isMissingKey) ...[
            _buildAlertBox(
              context: context,
              icon: Icons.vpn_key_outlined,
              color: accent,
              title: l10n.slipScannerMissingKeyTitle,
              body: l10n.slipScannerMissingKeyDesc,
            ),
            const SizedBox(height: 14),
            Material(
              color: accent,
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                key: const Key('slip_open_settings_btn'),
                borderRadius: BorderRadius.circular(12),
                onTap: _openSettingsAndRetry,
                child: Container(
                  height: 46,
                  alignment: Alignment.center,
                  child: Text(
                    l10n.slipScannerOpenSettings,
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: isDark ? const Color(0xFF161311) : Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ] else if (_errorCode != null) ...[
            _buildAlertBox(
              context: context,
              icon: Icons.error_outline_rounded,
              color: VaultTheme.negative(context),
              title: l10n.slipScannerReviewTitle,
              body: _resolveErrorMessage(l10n),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                if (_errorCode == SlipScanException.invalidApiKey) ...[
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _openSettingsAndRetry,
                      child: Text(l10n.slipScannerOpenSettings),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Material(
                    color: accent,
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: _runScan,
                      child: Container(
                        height: 44,
                        alignment: Alignment.center,
                        child: Text(
                          l10n.slipScannerRetry,
                          style: TextStyle(
                            fontFamily: VaultTheme.fontFamily,
                            fontWeight: FontWeight.w700,
                            color: isDark
                                ? const Color(0xFF161311)
                                : Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ] else if (_result != null) ...[
            if (_isDuplicate) ...[
              Container(
                key: const Key('slip_duplicate_warning'),
                padding: const EdgeInsets.all(10),
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: (isDark ? Colors.amber.shade700 : Colors.amber.shade100)
                      .withValues(alpha: isDark ? 0.25 : 0.75),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isDark
                        ? Colors.amber.shade400
                        : Colors.amber.shade700,
                    width: 0.8,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      size: 18,
                      color: isDark
                          ? Colors.amber.shade300
                          : Colors.amber.shade900,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.slipScannerDuplicateWarning,
                        style: TextStyle(
                          fontFamily: VaultTheme.fontFamily,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? Colors.amber.shade200
                              : Colors.amber.shade900,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            _buildResultCard(context, l10n, _result!),
            const SizedBox(height: 14),
            Material(
              color: accent,
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                key: const Key('slip_apply_btn'),
                borderRadius: BorderRadius.circular(12),
                onTap: () => Navigator.of(context).pop(_result),
                child: Container(
                  height: 48,
                  alignment: Alignment.center,
                  child: Text(
                    l10n.slipScannerApplyButton,
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: isDark ? const Color(0xFF161311) : Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAlertBox({
    required BuildContext context,
    required IconData icon,
    required Color color,
    required String title,
    required String body,
  }) {
    final isDark = VaultTheme.isDark(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.16 : 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: VaultTheme.primaryText(context),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  body,
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 12.5,
                    color: VaultTheme.secondaryText(context),
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultCard(
    BuildContext context,
    AppLocalizations l10n,
    SlipParseResult r,
  ) {
    final border = VaultTheme.border(context);
    final matchedAcc =
        r.matchedAccountId != null ? _accountsMap[r.matchedAccountId] : null;
    final matchedCat = r.suggestedCategoryId != null
        ? _categoriesMap[r.suggestedCategoryId]
        : null;

    final dateText = r.transactionDate != null
        ? DateFormat('d MMM yyyy • HH:mm').format(r.transactionDate!)
        : null;

    final rows = <(String, String)>[
      (
        l10n.slipScannerFieldAmount,
        Money(r.amountSatang).format(symbol: '฿'),
      ),
      if (r.feeSatang > 0)
        (
          l10n.slipScannerFieldFee,
          Money(r.feeSatang).format(symbol: '฿'),
        ),
      if (dateText != null) (l10n.slipScannerFieldDate, dateText),
      if (r.senderBankName != null && r.senderBankName!.isNotEmpty)
        (l10n.slipScannerFieldBank, r.senderBankName!),
      if (matchedAcc != null) (l10n.slipScannerFieldAccount, matchedAcc.name),
      if (r.recipientName != null && r.recipientName!.isNotEmpty)
        (l10n.slipScannerFieldRecipient, r.recipientName!),
      if (matchedCat != null)
        (l10n.slipScannerFieldCategory, matchedCat.localizedName(context)),
      if (r.transRef != null && r.transRef!.isNotEmpty)
        (l10n.slipScannerFieldRef, r.transRef!),
    ];

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: VaultTheme.surface(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border, width: 0.9),
      ),
      child: Column(
        children: [
          for (int i = 0; i < rows.length; i++) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 2,
                    child: Text(
                      rows[i].$1,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 12,
                        color: VaultTheme.secondaryText(context),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 3,
                    child: Text(
                      rows[i].$2,
                      textAlign: TextAlign.end,
                      style: i == 0
                          ? VaultTheme.tabular(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: VaultTheme.negative(context),
                            )
                          : TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: VaultTheme.primaryText(context),
                            ),
                    ),
                  ),
                ],
              ),
            ),
            if (i < rows.length - 1)
              Divider(height: 1, color: border.withValues(alpha: 0.6)),
          ],
        ],
      ),
    );
  }
}
