import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/database/daos/investments_dao.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/vault_theme.dart';
import '../../../../core/widgets/adaptive_form_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../data/market_price_sync_controller.dart';
import '../domain/market_price_models.dart';

class MonthlyValuationScreen extends ConsumerStatefulWidget {
  const MonthlyValuationScreen({super.key});

  static Future<bool?> show(BuildContext context) {
    return Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (context) => const MonthlyValuationScreen()),
    );
  }

  @override
  ConsumerState<MonthlyValuationScreen> createState() => _MonthlyValuationScreenState();
}

class _MonthlyValuationScreenState extends ConsumerState<MonthlyValuationScreen> {
  late DateTime _selectedMonth;
  late TextEditingController _usdFxController;
  late Future<PortfolioSummary> _summaryFuture;
  final Map<String, TextEditingController> _priceControllers = {};
  bool _isSaving = false;
  bool _isFetchingPrices = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedMonth = DateTime(now.year, now.month, 1);
    _usdFxController = TextEditingController(text: '35.000000');
    _summaryFuture = ref.read(investmentsDaoProvider).getPortfolioSummary();
    _loadLatestFx();
  }

  Future<void> _loadLatestFx() async {
    final fx = await ref.read(investmentsDaoProvider).getLatestUsdFxRate();
    if (mounted) {
      _usdFxController.text = fx.toString();
    }
  }

  @override
  void dispose() {
    _usdFxController.dispose();
    for (final c in _priceControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _saveAll(List<PortfolioAssetHolding> holdings) async {
    setState(() => _isSaving = true);
    final invDao = ref.read(investmentsDaoProvider);
    final rawFx = _usdFxController.text.trim().replaceAll(',', '.');
    final fxRateUsd = Decimal.tryParse(rawFx) ?? Decimal.parse('35.000000');

    // For the current month, record today's date (and supersede stale future end-of-month entries);
    // for historical months, use the last day of that month.
    final now = DateTime.now();
    final isCurrentMonth = _selectedMonth.year == now.year && _selectedMonth.month == now.month;
    final valuationDate = isCurrentMonth
        ? DateTime(now.year, now.month, now.day)
        : DateTime(_selectedMonth.year, _selectedMonth.month + 1, 0);

    int savedCount = 0;
    for (final h in holdings) {
      final ctrl = _priceControllers[h.asset.id];
      Decimal? pDecimal;
      int pSatang = h.currentPriceOriginalSatang;

      if (ctrl != null && ctrl.text.trim().isNotEmpty) {
        final parsed = Decimal.tryParse(ctrl.text.trim().replaceAll(',', '.'));
        if (parsed != null && parsed > Decimal.zero) {
          pDecimal = parsed;
          pSatang = (parsed * Decimal.fromInt(100)).round().toBigInt().toInt();
        }
      }

      final fx = h.asset.currencyCode == 'USD' ? fxRateUsd : Decimal.one;

      await invDao.recordAssetPrice(
        assetId: h.asset.id,
        priceDate: valuationDate,
        marketPriceOriginalSatang: pSatang,
        marketPriceOriginal: pDecimal,
        fxRate: fx,
        supersedeFutureDates: isCurrentMonth,
      );
      savedCount++;
    }

    setState(() => _isSaving = false);

    if (mounted) {
      ref.read(transactionsVersionProvider.notifier).state++;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('บันทึกราคาตลาดประจำเดือนสำเร็จ $savedCount รายการ')),
      );
      Navigator.of(context).pop(true);
    }
  }

  Future<void> _fetchAutoPrices() async {
    if (_isFetchingPrices || _isSaving) return;
    setState(() => _isFetchingPrices = true);
    try {
      final report = await ref
          .read(marketPriceSyncControllerProvider)
          .syncAllAssets(persistToDb: false, forceRefresh: true);
      if (!mounted) return;

      if (report.fxQuote != null) {
        _usdFxController.text = report.fxQuote!.rate.round(scale: 6).toStringAsFixed(6);
      }

      for (final item in report.results) {
        if (item.status == PriceSyncItemStatus.updated && item.newPriceOriginal != null) {
          final ctrl = _priceControllers[item.asset.id];
          final formatted = item.newPriceOriginal!.round(scale: 6).toString();
          if (ctrl != null) {
            ctrl.text = formatted;
          } else {
            _priceControllers[item.asset.id] = TextEditingController(text: formatted);
          }
        }
      }

      setState(() {});
      final l10n = AppLocalizations.of(context)!;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.priceSyncAppliedToForm(report.updatedCount))),
      );
    } catch (e) {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context)!;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${l10n.priceSyncReasonFetchError}: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isFetchingPrices = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isDark = VaultTheme.isDark(context);
    final bg = VaultTheme.background(context);
    final surface = VaultTheme.surface(context);
    final surfaceSubtle = VaultTheme.surfaceSubtle(context);
    final border = VaultTheme.border(context);
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final accent = VaultTheme.accent(context);
    final hairlineColor = border.withValues(alpha: isDark ? 0.45 : 0.7);

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: surface,
        foregroundColor: primaryText,
        title: Text(
          'อัปเดตราคาตลาดประจำเดือน',
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 16.5,
            fontWeight: FontWeight.bold,
            height: 1.2,
            color: primaryText,
          ),
          maxLines: 2,
          softWrap: true,
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, thickness: 0.6, color: hairlineColor),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: FutureBuilder<PortfolioSummary>(
              future: _summaryFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return Center(child: CircularProgressIndicator(color: accent));
                }

                final summary = snapshot.data;
                final holdings = summary?.holdings ?? [];

                if (holdings.isEmpty) {
                  return Center(
                    child: Text(
                      'ยังไม่มีสินทรัพย์คงเหลือในพอร์ตที่ต้องประเมินราคา',
                      style: TextStyle(fontFamily: VaultTheme.fontFamily, color: secondaryText),
                    ),
                  );
                }

                // Initialize controllers for each holding if not already
                for (final h in holdings) {
                  if (!_priceControllers.containsKey(h.asset.id)) {
                    final currentDec = h.currentPriceOriginal;
                    _priceControllers[h.asset.id] = TextEditingController(
                      text: currentDec != null
                          ? currentDec.toString()
                          : (h.currentPriceOriginalSatang > 0
                              ? Money(h.currentPriceOriginalSatang).toDecimal.toStringAsFixed(2)
                              : ''),
                    );
                  }
                }

                final hasUsdAsset = holdings.any((h) => h.asset.currencyCode == 'USD');

                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    // 1. Month Header & FX Rate (Minimal Flat Block)
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: surfaceSubtle.withValues(alpha: isDark ? 0.55 : 0.45),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: border.withValues(alpha: isDark ? 0.45 : 0.65), width: 0.7),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              Text(
                                'ประจำเดือน: ${DateFormat("MMMM yyyy", "th").format(_selectedMonth)}',
                                style: TextStyle(
                                  fontFamily: VaultTheme.fontFamily,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15.5,
                                  color: primaryText,
                                ),
                              ),
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: accent,
                                  side: BorderSide(color: border),
                                ),
                                icon: const Icon(Icons.calendar_month, size: 18),
                                label: const Text('เปลี่ยนเดือน'),
                                onPressed: () async {
                                  final picked = await showDatePicker(
                                    context: context,
                                    initialDate: _selectedMonth,
                                    firstDate: DateTime(2020),
                                    lastDate: DateTime(2030),
                                  );
                                  if (picked != null) {
                                    setState(() => _selectedMonth = DateTime(picked.year, picked.month, 1));
                                  }
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.tonalIcon(
                              style: FilledButton.styleFrom(
                                backgroundColor: accent.withValues(alpha: isDark ? 0.22 : 0.14),
                                foregroundColor: accent,
                              ),
                              icon: _isFetchingPrices
                                  ? SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(strokeWidth: 2, color: accent),
                                    )
                                  : const Icon(Icons.sync_rounded, size: 18),
                              label: Text(
                                _isFetchingPrices ? l10n.syncingMarketPrices : l10n.fetchCurrentPricesAuto,
                                overflow: TextOverflow.ellipsis,
                              ),
                              onPressed: _isFetchingPrices || _isSaving ? null : _fetchAutoPrices,
                            ),
                          ),
                          if (hasUsdAsset) ...[
                            Divider(height: 24, thickness: 0.6, color: hairlineColor),
                            Row(
                              children: [
                                Expanded(
                                  flex: 3,
                                  child: Text(
                                    'อัตราแลกเปลี่ยน USD/THB ประจำเดือนนี้:',
                                    style: TextStyle(
                                      fontFamily: VaultTheme.fontFamily,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13,
                                      color: primaryText,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  flex: 2,
                                  child: TextField(
                                    controller: _usdFxController,
                                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*'))],
                                    style: VaultTheme.tabular(fontSize: 14, color: primaryText),
                                    decoration: AdaptiveFormModalShell.inputDecoration(
                                      context,
                                      labelText: 'FX (฿)',
                                      suffixText: '฿',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    // 2. Holdings List (Minimal Flat with hairlines)
                    Text(
                      'กรอกราคาปิดสิ้นงวดของแต่ละสินทรัพย์',
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 14.5,
                        fontWeight: FontWeight.bold,
                        color: primaryText,
                      ),
                    ),
                    const SizedBox(height: 8),

                    ...List.generate(holdings.length, (idx) {
                      final h = holdings[idx];
                      final ctrl = _priceControllers[h.asset.id]!;
                      final costMoney = Money(h.totalCostThbSatang);

                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              h.asset.symbol,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontFamily: VaultTheme.fontFamily,
                                                fontWeight: FontWeight.bold,
                                                fontSize: 15.5,
                                                color: primaryText,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: accent.withValues(alpha: isDark ? 0.18 : 0.12),
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              h.asset.currencyCode,
                                              style: TextStyle(
                                                fontFamily: VaultTheme.fontFamily,
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w700,
                                                color: accent,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        h.asset.name,
                                        style: TextStyle(
                                          fontFamily: VaultTheme.fontFamily,
                                          fontSize: 12.5,
                                          color: secondaryText,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        'ถืออยู่: ${h.totalQuantity} หน่วย · ต้นทุน ${costMoney.format(symbol: '฿')}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: VaultTheme.tabular(fontSize: 11.5, color: secondaryText),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                SizedBox(
                                  width: 132,
                                  child: TextField(
                                    controller: ctrl,
                                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*'))],
                                    textAlign: TextAlign.end,
                                    style: VaultTheme.tabular(fontSize: 14, fontWeight: FontWeight.w600, color: primaryText),
                                    decoration: AdaptiveFormModalShell.inputDecoration(
                                      context,
                                      labelText: 'ราคา (${h.asset.currencyCode})',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (idx < holdings.length - 1)
                            Divider(height: 1, thickness: 0.6, color: hairlineColor),
                        ],
                      );
                    }),

                    const SizedBox(height: 24),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: accent,
                        foregroundColor: isDark ? const Color(0xFF161311) : Colors.white,
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      icon: _isSaving
                          ? SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: isDark ? const Color(0xFF161311) : Colors.white,
                              ),
                            )
                          : const Icon(Icons.check_circle_outline),
                      label: Text(_isSaving ? 'กำลังบันทึก...' : 'บันทึกราคาตลาดทั้งหมด (${holdings.length} รายการ)'),
                      onPressed: _isSaving ? null : () => _saveAll(holdings),
                    ),
                    const SizedBox(height: 32),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
