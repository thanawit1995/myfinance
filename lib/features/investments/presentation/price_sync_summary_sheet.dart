import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import '../../../../l10n/app_localizations.dart';
import '../domain/market_price_models.dart';

/// Modal bottom sheet summarizing the results of a market price & FX sync run.
///
/// When [onConfirmSave] is provided, displays a preview with Cancel and Save buttons
/// so the user can review old vs. new prices before committing them to the database.
class PriceSyncSummarySheet extends StatefulWidget {
  final PortfolioPriceSyncReport report;
  final Future<void> Function()? onConfirmSave;

  const PriceSyncSummarySheet({
    super.key,
    required this.report,
    this.onConfirmSave,
  });

  static Future<bool?> show(
    BuildContext context,
    PortfolioPriceSyncReport report, {
    Future<void> Function()? onConfirmSave,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => PriceSyncSummarySheet(
        report: report,
        onConfirmSave: onConfirmSave,
      ),
    );
  }

  @override
  State<PriceSyncSummarySheet> createState() => _PriceSyncSummarySheetState();
}

class _PriceSyncSummarySheetState extends State<PriceSyncSummarySheet> {
  bool _isSaving = false;

  Future<void> _handleSave() async {
    final onConfirm = widget.onConfirmSave;
    if (onConfirm == null || _isSaving) return;
    setState(() => _isSaving = true);
    try {
      await onConfirm();
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        final l10n = AppLocalizations.of(context)!;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${l10n.priceSyncReasonFetchError}: $e')),
        );
      }
    }
  }

  String _formatDecimalPrice(Decimal? value, String currencyCode) {
    if (value == null) return '-';
    final rounded = value.round(scale: 4);
    final str = rounded.toString();
    final symbol = currencyCode == 'USD' ? '\$' : '฿';
    return '$symbol$str';
  }

  String _reasonText(AppLocalizations l10n, PriceSyncItemResult item) {
    switch (item.reasonCode) {
      case PriceSyncReasonCode.gpfManual:
        return l10n.priceSyncReasonGpfManual;
      case PriceSyncReasonCode.fundNotFound:
        return l10n.priceSyncReasonFundNotFound;
      case PriceSyncReasonCode.bondManual:
        return l10n.priceSyncReasonBondManual;
      case PriceSyncReasonCode.manualMode:
        return l10n.priceSyncReasonManualMode;
      case PriceSyncReasonCode.webProxyNeeded:
        return l10n.priceSyncReasonWebProxyNeeded;
      case PriceSyncReasonCode.webProxyUpdateNeeded:
        return l10n.priceSyncReasonWebProxyUpdateNeeded;
      case PriceSyncReasonCode.fetchError:
        return item.errorDetail != null && item.errorDetail!.isNotEmpty
            ? '${l10n.priceSyncReasonFetchError} (${item.errorDetail})'
            : l10n.priceSyncReasonFetchError;
      case PriceSyncReasonCode.none:
        return item.sourceName ?? '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final report = widget.report;
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final hasSaveableChanges = report.updatedCount > 0 || report.fxQuote != null;
    final showSaveActions = widget.onConfirmSave != null && hasSaveableChanges;

    final updatedBg = isDark ? const Color(0xFF143D29) : const Color(0xFFE6F6EC);
    final updatedFg = isDark ? const Color(0xFF6EE7B7) : const Color(0xFF136F3D);

    final skippedBg = isDark ? const Color(0xFF3A2E14) : const Color(0xFFFFF4DE);
    final skippedFg = isDark ? const Color(0xFFFCD34D) : const Color(0xFF925800);

    final failedBg = isDark ? const Color(0xFF471C1F) : const Color(0xFFFDECEC);
    final failedFg = isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB42318);

    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 600,
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        child: Material(
          color: colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          clipBehavior: Clip.antiAlias,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: colorScheme.outlineVariant,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Icon(Icons.sync_rounded, color: colorScheme.primary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          l10n.priceSyncSummaryTitle,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            height: 1.3,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: _isSaving ? null : () => Navigator.of(context).pop(false),
                      ),
                    ],
                  ),
                  if (showSaveActions) ...[
                    const SizedBox(height: 6),
                    Text(
                      l10n.priceSyncPreviewHint,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        height: 1.35,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),

                  // FX Card
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: colorScheme.outlineVariant),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          report.fxQuote != null ? Icons.currency_exchange_rounded : Icons.warning_amber_rounded,
                          color: report.fxQuote != null ? colorScheme.primary : skippedFg,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l10n.priceSyncFxRateLabel,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                  height: 1.3,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                report.fxQuote != null
                                    ? '1 USD = ${report.fxQuote!.rate.round(scale: 6)} THB (${report.fxQuote!.sourceName})'
                                    : l10n.priceSyncFxFetchFailed,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Status count chips
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _SummaryBadge(
                        label: l10n.priceSyncUpdatedCount(report.updatedCount),
                        backgroundColor: updatedBg,
                        foregroundColor: updatedFg,
                      ),
                      if (report.skippedCount > 0)
                        _SummaryBadge(
                          label: l10n.priceSyncSkippedCount(report.skippedCount),
                          backgroundColor: skippedBg,
                          foregroundColor: skippedFg,
                        ),
                      if (report.failedCount > 0)
                        _SummaryBadge(
                          label: l10n.priceSyncFailedCount(report.failedCount),
                          backgroundColor: failedBg,
                          foregroundColor: failedFg,
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Items list
                  if (report.results.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: Text(
                          l10n.priceSyncNoAssets,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    )
                  else
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: report.results.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (ctx, index) {
                          final item = report.results[index];
                          final Color chipBg;
                          final Color chipFg;
                          final String chipLabel;

                          switch (item.status) {
                            case PriceSyncItemStatus.updated:
                              chipBg = updatedBg;
                              chipFg = updatedFg;
                              chipLabel = l10n.priceSyncStatusUpdated;
                            case PriceSyncItemStatus.skipped:
                              chipBg = skippedBg;
                              chipFg = skippedFg;
                              chipLabel = l10n.priceSyncStatusSkipped;
                            case PriceSyncItemStatus.failed:
                              chipBg = failedBg;
                              chipFg = failedFg;
                              chipLabel = l10n.priceSyncStatusFailed;
                          }

                          return Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: colorScheme.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: colorScheme.outlineVariant),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${item.asset.symbol} · ${item.asset.name}',
                                        style: theme.textTheme.bodyMedium?.copyWith(
                                          fontWeight: FontWeight.bold,
                                          height: 1.3,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: chipBg,
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        chipLabel,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: chipFg,
                                          height: 1.2,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                if (item.status == PriceSyncItemStatus.updated) ...[
                                  Text(
                                    item.previousPriceOriginal != null
                                        ? '${_formatDecimalPrice(item.previousPriceOriginal, item.currencyCode)} → ${_formatDecimalPrice(item.newPriceOriginal, item.currencyCode)}'
                                        : _formatDecimalPrice(item.newPriceOriginal, item.currencyCode),
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: updatedFg,
                                      height: 1.3,
                                    ),
                                  ),
                                  if (item.sourceName != null && item.sourceName!.isNotEmpty)
                                    Text(
                                      item.sourceName!,
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        color: colorScheme.onSurfaceVariant,
                                        height: 1.3,
                                      ),
                                    ),
                                ] else
                                  Text(
                                    _reasonText(l10n, item),
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                      height: 1.35,
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  const SizedBox(height: 14),
                  if (showSaveActions)
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(48),
                            ),
                            onPressed: _isSaving ? null : () => Navigator.of(context).pop(false),
                            child: Text(
                              l10n.priceSyncCancel,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size.fromHeight(48),
                            ),
                            icon: _isSaving
                                ? SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: colorScheme.onPrimary,
                                    ),
                                  )
                                : const Icon(Icons.save_rounded),
                            label: Text(
                              _isSaving
                                  ? l10n.priceSyncSaving
                                  : (report.updatedCount > 0
                                      ? l10n.priceSyncSaveAll(report.updatedCount)
                                      : l10n.priceSyncSaveFxOnly),
                              overflow: TextOverflow.ellipsis,
                            ),
                            onPressed: _isSaving ? null : _handleSave,
                          ),
                        ),
                      ],
                    )
                  else
                    FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                      onPressed: () => Navigator.of(context).pop(false),
                      child: Text(l10n.priceSyncClose),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SummaryBadge extends StatelessWidget {
  final String label;
  final Color backgroundColor;
  final Color foregroundColor;

  const _SummaryBadge({
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: foregroundColor,
          height: 1.25,
        ),
      ),
    );
  }
}
