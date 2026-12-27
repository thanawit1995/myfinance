import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/money/money.dart';
import '../../../core/theme/vault_theme.dart';
import '../../../core/widgets/adaptive_form_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/portfolio_rebalance_export_service.dart';

class PortfolioExportSheet extends ConsumerStatefulWidget {
  final String? activePortfolioFilterId;
  final String? activePortfolioFilterName;
  final PortfolioRebalanceSnapshot? initialSnapshotOverride;

  const PortfolioExportSheet({
    super.key,
    this.activePortfolioFilterId,
    this.activePortfolioFilterName,
    this.initialSnapshotOverride,
  });

  static Future<void> show(
    BuildContext context, {
    String? activePortfolioFilterId,
    String? activePortfolioFilterName,
  }) {
    return showAdaptiveFormModal<void>(
      context: context,
      builder: (_, isBottomSheet) => _PortfolioExportModalContainer(
        isBottomSheet: isBottomSheet,
        activePortfolioFilterId: activePortfolioFilterId,
        activePortfolioFilterName: activePortfolioFilterName,
      ),
    );
  }

  @override
  ConsumerState<PortfolioExportSheet> createState() => _PortfolioExportSheetState();
}

class _PortfolioExportModalContainer extends StatelessWidget {
  final bool isBottomSheet;
  final String? activePortfolioFilterId;
  final String? activePortfolioFilterName;

  const _PortfolioExportModalContainer({
    required this.isBottomSheet,
    this.activePortfolioFilterId,
    this.activePortfolioFilterName,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AdaptiveFormModalShell(
      isBottomSheet: isBottomSheet,
      title: l10n.invExportMenuTitle,
      subtitle: l10n.invExportSheetSubtitle,
      leadingIcon: Icons.file_download_outlined,
      accentColor: VaultTheme.accent(context),
      body: PortfolioExportSheet(
        activePortfolioFilterId: activePortfolioFilterId,
        activePortfolioFilterName: activePortfolioFilterName,
      ),
    );
  }
}

class _PortfolioExportSheetState extends ConsumerState<PortfolioExportSheet> {
  bool _scopeCurrentOnly = false;
  bool _includeCash = true;
  bool _isLoading = false;
  bool _isExportingExcel = false;
  PortfolioRebalanceSnapshot? _snapshot;
  Object? _error;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    if (widget.initialSnapshotOverride != null) {
      _snapshot = widget.initialSnapshotOverride;
      _includeCash = widget.initialSnapshotOverride!.includeCash;
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadSnapshot());
    }
  }

  Future<void> _loadSnapshot() async {
    final gen = ++_loadGeneration;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final isThai = Localizations.localeOf(context).languageCode == 'th';
      final snapshot = await PortfolioRebalanceExportService.loadFromDatabase(
        investmentsDao: ref.read(investmentsDaoProvider),
        accountsDao: ref.read(accountsDaoProvider),
        portfolioFilterId: _scopeCurrentOnly ? widget.activePortfolioFilterId : null,
        includeCash: _includeCash,
        isThai: isThai,
      );
      if (!mounted || gen != _loadGeneration) return;
      setState(() {
        _snapshot = snapshot;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted || gen != _loadGeneration) return;
      setState(() {
        _error = e;
        _isLoading = false;
      });
    }
  }

  Future<void> _exportExcel() async {
    final snapshot = _snapshot;
    if (snapshot == null || snapshot.items.isEmpty || _isExportingExcel) return;
    final l10n = AppLocalizations.of(context)!;
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    setState(() => _isExportingExcel = true);
    try {
      final bytes = PortfolioRebalanceExportService.buildRebalanceExcelBytes(
        snapshot,
        isThai: isThai,
      );
      final fileName = PortfolioRebalanceExportService.buildFileName(snapshot.generatedAt);
      final savedPath = await PortfolioRebalanceExportService.saveOrShareExcel(
        bytes: bytes,
        fileName: fileName,
        isThai: isThai,
      );
      if (!mounted) return;
      if (savedPath != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.invExportExcelSuccess)),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e')),
      );
    } finally {
      if (mounted) setState(() => _isExportingExcel = false);
    }
  }

  Future<void> _copyAiSummary() async {
    final snapshot = _snapshot;
    if (snapshot == null || snapshot.items.isEmpty) return;
    final l10n = AppLocalizations.of(context)!;
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final markdown = PortfolioRebalanceExportService.buildAiPromptMarkdown(
      snapshot,
      isThai: isThai,
    );
    await Clipboard.setData(ClipboardData(text: markdown));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.invExportCopiedAi)),
    );
  }

  Future<void> _shareAiSummary() async {
    final snapshot = _snapshot;
    if (snapshot == null || snapshot.items.isEmpty) return;
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final markdown = PortfolioRebalanceExportService.buildAiPromptMarkdown(
      snapshot,
      isThai: isThai,
    );
    await Share.share(markdown);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isDark = VaultTheme.isDark(context);
    final accent = VaultTheme.accent(context);
    final borderColor = VaultTheme.border(context);
    final hasScopedFilter = widget.activePortfolioFilterId != null &&
        widget.activePortfolioFilterName != null &&
        widget.activePortfolioFilterName!.trim().isNotEmpty;
    final snapshot = _snapshot;
    final canExport = snapshot != null && snapshot.items.isNotEmpty && !_isLoading;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasScopedFilter) ...[
          Text(
            l10n.invExportScopeLabel,
            style: TextStyle(
              fontFamily: VaultTheme.fontFamily,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: VaultTheme.secondaryText(context),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: Text(l10n.invExportScopeAll, overflow: TextOverflow.ellipsis),
                selected: !_scopeCurrentOnly,
                onSelected: (_) {
                  if (_scopeCurrentOnly) {
                    setState(() => _scopeCurrentOnly = false);
                    if (widget.initialSnapshotOverride == null) _loadSnapshot();
                  }
                },
              ),
              ChoiceChip(
                label: Text(
                  l10n.invExportScopeCurrent(widget.activePortfolioFilterName!),
                  overflow: TextOverflow.ellipsis,
                ),
                selected: _scopeCurrentOnly,
                onSelected: (_) {
                  if (!_scopeCurrentOnly) {
                    setState(() => _scopeCurrentOnly = true);
                    if (widget.initialSnapshotOverride == null) _loadSnapshot();
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        Material(
          color: VaultTheme.surfaceSubtle(context).withValues(alpha: isDark ? 0.45 : 0.65),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: borderColor.withValues(alpha: 0.7), width: 0.8),
          ),
          clipBehavior: Clip.antiAlias,
          child: SwitchListTile.adaptive(
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            title: Text(
              l10n.invExportIncludeCashTitle,
              style: TextStyle(
                fontFamily: VaultTheme.fontFamily,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: VaultTheme.primaryText(context),
              ),
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                l10n.invExportIncludeCashDesc,
                style: TextStyle(
                  fontFamily: VaultTheme.fontFamily,
                  fontSize: 11.5,
                  color: VaultTheme.secondaryText(context),
                ),
              ),
            ),
            value: _includeCash,
            onChanged: (val) {
              setState(() => _includeCash = val);
              if (widget.initialSnapshotOverride == null) _loadSnapshot();
            },
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: VaultTheme.surfaceSubtle(context).withValues(alpha: isDark ? 0.55 : 0.75),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor.withValues(alpha: 0.7), width: 0.8),
          ),
          child: _isLoading
              ? const SizedBox(
                  height: 54,
                  child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                )
              : _error != null
                  ? Text(
                      '$_error',
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 12.5,
                        color: VaultTheme.negative(context),
                      ),
                    )
                  : snapshot == null || snapshot.items.isEmpty
                      ? Text(
                          l10n.invExportEmptyNote,
                          style: TextStyle(
                            fontFamily: VaultTheme.fontFamily,
                            fontSize: 13,
                            color: VaultTheme.secondaryText(context),
                          ),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    l10n.invExportPreviewTotal,
                                    style: TextStyle(
                                      fontFamily: VaultTheme.fontFamily,
                                      fontSize: 12.5,
                                      color: VaultTheme.secondaryText(context),
                                    ),
                                  ),
                                ),
                                Flexible(
                                  child: Text(
                                    Money(snapshot.totalValueThbSatang).format(symbol: '฿'),
                                    overflow: TextOverflow.ellipsis,
                                    style: VaultTheme.tabular(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800,
                                      color: VaultTheme.primaryText(context),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                _PreviewPill(
                                  label: l10n.invExportPreviewAssets(snapshot.assetCount),
                                  color: accent,
                                ),
                                if (_includeCash)
                                  _PreviewPill(
                                    label: l10n.invExportPreviewCashBuckets(snapshot.cashBuckets.length),
                                    color: VaultTheme.positive(context),
                                  ),
                              ],
                            ),
                            if (snapshot.stalePriceAssetCount > 0) ...[
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Icon(
                                    Icons.schedule_rounded,
                                    size: 14,
                                    color: isDark ? Colors.amber.shade300 : Colors.amber.shade800,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      l10n.invExportStalePriceNote(snapshot.stalePriceAssetCount),
                                      style: TextStyle(
                                        fontFamily: VaultTheme.fontFamily,
                                        fontSize: 11.5,
                                        color: isDark ? Colors.amber.shade200 : Colors.amber.shade900,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 48,
          child: FilledButton.icon(
            onPressed: (canExport && !_isExportingExcel) ? _exportExcel : null,
            icon: _isExportingExcel
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.table_chart_outlined),
            label: Text(
              l10n.invExportExcelAction,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 48,
          child: OutlinedButton.icon(
            onPressed: canExport ? _copyAiSummary : null,
            icon: const Icon(Icons.content_copy_rounded),
            label: Text(
              l10n.invExportCopyAiAction,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 44,
          child: TextButton.icon(
            onPressed: canExport ? _shareAiSummary : null,
            icon: const Icon(Icons.share_outlined, size: 18),
            label: Text(
              l10n.invExportShareAiAction,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ],
    );
  }
}

class _PreviewPill extends StatelessWidget {
  final String label;
  final Color color;

  const _PreviewPill({
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = VaultTheme.isDark(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.22 : 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: isDark ? 0.45 : 0.28), width: 0.7),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: VaultTheme.fontFamily,
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: isDark ? Colors.white.withValues(alpha: 0.92) : color,
        ),
      ),
    );
  }
}
