import 'package:flutter/material.dart';
import '../../../../core/theme/vault_theme.dart';
import '../../../../core/widgets/app_dropdown.dart';
import '../../../../l10n/app_localizations.dart';
import '../data/gemini_slip_config.dart';
import '../data/gemini_slip_scanner_service.dart';

/// Settings screen for configuring the user's free Google Gemini API Key
/// (stored encrypted on device via FlutterSecureStorage) and preferred model.
class SlipScannerSettingsScreen extends StatefulWidget {
  final GeminiSlipConfig? config;
  final GeminiSlipScannerService? scannerService;

  const SlipScannerSettingsScreen({
    super.key,
    this.config,
    this.scannerService,
  });

  @override
  State<SlipScannerSettingsScreen> createState() =>
      _SlipScannerSettingsScreenState();
}

class _SlipScannerSettingsScreenState extends State<SlipScannerSettingsScreen> {
  late final GeminiSlipConfig _config;
  late final GeminiSlipScannerService _scanner;

  final TextEditingController _keyController = TextEditingController();
  bool _obscureKey = true;
  bool _hasKey = false;
  bool _isLoading = true;
  bool _isTesting = false;
  String _selectedModel = GeminiSlipConfig.defaultModel;

  @override
  void initState() {
    super.initState();
    _config = widget.config ?? const GeminiSlipConfig();
    _scanner = widget.scannerService ?? GeminiSlipScannerService(config: _config);
    _loadState();
  }

  @override
  void dispose() {
    _keyController.dispose();
    super.dispose();
  }

  Future<void> _loadState() async {
    final key = await _config.loadApiKey();
    final model = await _config.loadModel();
    if (!mounted) return;
    setState(() {
      _hasKey = key != null && key.isNotEmpty;
      if (key != null) {
        _keyController.text = key;
      }
      _selectedModel = model;
      _isLoading = false;
    });
  }

  Future<void> _saveKey() async {
    final l10n = AppLocalizations.of(context)!;
    final trimmed = _keyController.text.trim();
    if (trimmed.isEmpty) {
      await _clearKey();
      return;
    }
    await _config.saveApiKey(trimmed);
    await _config.saveModel(_selectedModel);
    if (!mounted) return;
    setState(() => _hasKey = true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.slipScannerKeySaved)),
    );
  }

  Future<void> _clearKey() async {
    final l10n = AppLocalizations.of(context)!;
    await _config.clearApiKey();
    if (!mounted) return;
    setState(() {
      _hasKey = false;
      _keyController.clear();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.slipScannerKeyCleared)),
    );
  }

  Future<void> _testConnection() async {
    final l10n = AppLocalizations.of(context)!;
    final key = _keyController.text.trim();
    if (key.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.slipScannerMissingKeyTitle)),
      );
      return;
    }

    setState(() => _isTesting = true);
    try {
      await _scanner.testConnection(apiKey: key, model: _selectedModel);
      await _config.saveApiKey(key);
      await _config.saveModel(_selectedModel);
      if (!mounted) return;
      setState(() {
        _hasKey = true;
        _isTesting = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.slipScannerTestSuccess)),
      );
    } on SlipScanException catch (e) {
      if (!mounted) return;
      setState(() => _isTesting = false);
      final msg = switch (e.code) {
        SlipScanException.invalidApiKey => l10n.slipScannerErrorInvalidKey,
        SlipScanException.quotaExceeded => l10n.slipScannerErrorQuota,
        _ => l10n.slipScannerErrorNetwork,
      };
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } catch (_) {
      if (!mounted) return;
      setState(() => _isTesting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.slipScannerErrorNetwork)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final border = VaultTheme.border(context);
    final surface = VaultTheme.surface(context);
    final accent = VaultTheme.accent(context);
    final positive = VaultTheme.positive(context);
    final negative = VaultTheme.negative(context);
    final isDark = VaultTheme.isDark(context);

    final statusColor = _hasKey ? positive : VaultTheme.secondaryText(context);

    return Scaffold(
      backgroundColor: VaultTheme.background(context),
      appBar: AppBar(
        backgroundColor: surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          l10n.slipScannerSettingsTitle,
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: VaultTheme.primaryText(context),
            height: 1.3,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, thickness: 0.75, color: border),
        ),
      ),
      body: SafeArea(
        top: false,
        child: _isLoading
            ? Center(child: CircularProgressIndicator(color: accent))
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 920),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 36),
                    children: [
                      // Status pill + Guide card
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: border, width: 0.9),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: statusColor.withValues(
                                      alpha: isDark ? 0.20 : 0.12,
                                    ),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        _hasKey
                                            ? Icons.verified_user_rounded
                                            : Icons.key_off_rounded,
                                        size: 14,
                                        color: statusColor,
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        _hasKey
                                            ? l10n.slipScannerKeyConfigured
                                            : l10n.slipScannerKeyNotConfigured,
                                        style: TextStyle(
                                          fontFamily: VaultTheme.fontFamily,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: statusColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              l10n.slipScannerApiKeyGuide,
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontSize: 12.5,
                                color: VaultTheme.primaryText(context),
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: accent.withValues(
                                  alpha: isDark ? 0.14 : 0.08,
                                ),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    Icons.ios_share_rounded,
                                    size: 16,
                                    color: accent,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      l10n.slipScannerShareTip,
                                      style: TextStyle(
                                        fontFamily: VaultTheme.fontFamily,
                                        fontSize: 12,
                                        color: VaultTheme.primaryText(context),
                                        height: 1.35,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 14),

                      // Input & Model Card
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: border, width: 0.9),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextField(
                              key: const Key('slip_api_key_field'),
                              controller: _keyController,
                              obscureText: _obscureKey,
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontSize: 13.5,
                                color: VaultTheme.primaryText(context),
                              ),
                              decoration: InputDecoration(
                                labelText: l10n.slipScannerApiKeyLabel,
                                hintText: l10n.slipScannerApiKeyHint,
                                prefixIcon: const Icon(Icons.vpn_key_outlined),
                                suffixIcon: IconButton(
                                  icon: Icon(
                                    _obscureKey
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                  ),
                                  onPressed: () {
                                    setState(() => _obscureKey = !_obscureKey);
                                  },
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              l10n.slipScannerModelLabel,
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: VaultTheme.secondaryText(context),
                              ),
                            ),
                            const SizedBox(height: 6),
                            AppDropdownFormField<String>(
                              value: _selectedModel,
                              isExpanded: true,
                              decoration: InputDecoration(
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              items: GeminiSlipConfig.supportedModels
                                  .map(
                                    (m) => DropdownMenuItem<String>(
                                      value: m,
                                      child: Text(
                                        m,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (val) {
                                if (val != null) {
                                  setState(() => _selectedModel = val);
                                  _config.saveModel(val);
                                }
                              },
                            ),
                            const SizedBox(height: 16),

                            // Action Buttons
                            Row(
                              children: [
                                Expanded(
                                  child: Material(
                                    color: accent,
                                    borderRadius: BorderRadius.circular(12),
                                    child: InkWell(
                                      key: const Key('slip_save_key_btn'),
                                      borderRadius: BorderRadius.circular(12),
                                      onTap: _saveKey,
                                      child: Container(
                                        height: 46,
                                        alignment: Alignment.center,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                        ),
                                        child: Text(
                                          l10n.slipScannerSaveKey,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: VaultTheme.fontFamily,
                                            fontSize: 13.5,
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
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Material(
                                    color: surface,
                                    borderRadius: BorderRadius.circular(12),
                                    child: InkWell(
                                      key: const Key('slip_test_btn'),
                                      borderRadius: BorderRadius.circular(12),
                                      onTap: _isTesting ? null : _testConnection,
                                      child: Container(
                                        height: 46,
                                        alignment: Alignment.center,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                        ),
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          border: Border.all(color: border),
                                        ),
                                        child: _isTesting
                                            ? SizedBox(
                                                width: 18,
                                                height: 18,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 2,
                                                  color: accent,
                                                ),
                                              )
                                            : Text(
                                                l10n.slipScannerTestConnection,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontFamily:
                                                      VaultTheme.fontFamily,
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w700,
                                                  color: accent,
                                                ),
                                              ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (_hasKey) ...[
                              const SizedBox(height: 10),
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton.icon(
                                  key: const Key('slip_clear_key_btn'),
                                  onPressed: _clearKey,
                                  icon: Icon(
                                    Icons.delete_outline_rounded,
                                    size: 18,
                                    color: negative,
                                  ),
                                  label: Text(
                                    l10n.slipScannerClearKey,
                                    style: TextStyle(
                                      fontFamily: VaultTheme.fontFamily,
                                      color: negative,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}
