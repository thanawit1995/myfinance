import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/vault_theme.dart';
import '../../../../core/widgets/adaptive_form_modal.dart';

class LotInspectionScreen extends ConsumerStatefulWidget {
  final Asset asset;

  const LotInspectionScreen({super.key, required this.asset});

  static Future<void> show(BuildContext context, Asset asset) {
    return Navigator.of(context).push(
      MaterialPageRoute(builder: (context) => LotInspectionScreen(asset: asset)),
    );
  }

  @override
  ConsumerState<LotInspectionScreen> createState() => _LotInspectionScreenState();
}

class _LotInspectionScreenState extends ConsumerState<LotInspectionScreen> {
  Future<void> _showEditLotDialog(InvestmentLot lot) async {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final invDao = ref.read(investmentsDaoProvider);

    DateTime editDate = lot.buyDate;
    final qtyCtrl = TextEditingController(text: lot.quantity);
    final priceStr = lot.pricePerUnitOriginal ?? Money(lot.costPerUnitOriginalSatang).toDecimal.toStringAsFixed(4);
    final priceCtrl = TextEditingController(text: priceStr);
    final fxCtrl = TextEditingController(text: lot.fxRate);
    final feeCtrl = TextEditingController(text: Money(lot.feeThbSatang).toDecimal.toStringAsFixed(2));

    // Fetch existing transaction note
    final tx = await (ref.read(databaseProvider).select(ref.read(databaseProvider).transactions)
          ..where((t) => t.id.equals(lot.buyTransactionId)))
        .getSingleOrNull();
    final noteCtrl = TextEditingController(text: tx?.note ?? '');

    if (!mounted) {
      qtyCtrl.dispose();
      priceCtrl.dispose();
      fxCtrl.dispose();
      feeCtrl.dispose();
      noteCtrl.dispose();
      return;
    }

    bool? updated;
    try {
      updated = await showAdaptiveFormModal<bool>(
      context: context,
      builder: (dlgCtx, isBottomSheet) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final isDark = VaultTheme.isDark(ctx);
          final primaryText = VaultTheme.primaryText(ctx);
          final secondaryText = VaultTheme.secondaryText(ctx);
          final border = VaultTheme.border(ctx);
          final surfaceSubtle = VaultTheme.surfaceSubtle(ctx);
          final accent = VaultTheme.accent(ctx);

          return AdaptiveFormModalShell(
            isBottomSheet: isBottomSheet,
            title: isThai ? 'แก้ไขข้อมูล Lot ซื้อ' : 'Edit Buy Lot',
            leadingIcon: Icons.edit_note_rounded,
            maxDialogWidth: 500,
            body: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  isThai
                      ? 'ระบบจะอัปเดตธุรกรรมในบัญชี และคำนวณการจัดสรรต้นทุน/กำไร FIFO ใหม่ทั้งหมดให้อัตโนมัติ'
                      : 'Transaction in ledger will update and FIFO lot consumptions will be recalculated automatically.',
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 12,
                    color: secondaryText,
                  ),
                ),
                const SizedBox(height: 14),

                // Date
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: editDate,
                      firstDate: DateTime(2015),
                      lastDate: DateTime(2035),
                    );
                    if (picked != null) {
                      setDlgState(() => editDate = picked);
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                    decoration: BoxDecoration(
                      color: surfaceSubtle.withValues(alpha: isDark ? 0.5 : 0.45),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: border.withValues(alpha: 0.75), width: 0.8),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.calendar_today, size: 18, color: accent),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            DateFormat('d MMM yyyy').format(editDate),
                            style: TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: primaryText,
                            ),
                          ),
                        ),
                        Icon(Icons.edit_calendar, size: 18, color: secondaryText),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // Quantity
                TextField(
                  controller: qtyCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*'))],
                  style: VaultTheme.tabular(fontSize: 14, color: primaryText),
                  decoration: AdaptiveFormModalShell.inputDecoration(
                    ctx,
                    labelText: isThai ? 'จำนวนหน่วยที่ซื้อ (Quantity) *' : 'Quantity *',
                  ),
                ),
                const SizedBox(height: 12),

                // Price
                TextField(
                  controller: priceCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*'))],
                  style: VaultTheme.tabular(fontSize: 14, color: primaryText),
                  decoration: AdaptiveFormModalShell.inputDecoration(
                    ctx,
                    labelText: isThai
                        ? 'ราคาต่อหน่วย (${widget.asset.currencyCode}) *'
                        : 'Price per Unit (${widget.asset.currencyCode}) *',
                  ),
                ),
                const SizedBox(height: 12),

                // FX Rate (if foreign)
                if (widget.asset.currencyCode != 'THB') ...[
                  TextField(
                    controller: fxCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*'))],
                    style: VaultTheme.tabular(fontSize: 14, color: primaryText),
                    decoration: AdaptiveFormModalShell.inputDecoration(
                      ctx,
                      labelText: isThai
                          ? 'อัตราแลกเปลี่ยน FX (฿ ต่อ 1 ${widget.asset.currencyCode}) *'
                          : 'FX Rate *',
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                // Fee
                TextField(
                  controller: feeCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*'))],
                  style: VaultTheme.tabular(fontSize: 14, color: primaryText),
                  decoration: AdaptiveFormModalShell.inputDecoration(
                    ctx,
                    labelText: isThai ? 'ค่าธรรมเนียม (บาท THB)' : 'Fee (THB)',
                  ),
                ),
                const SizedBox(height: 12),

                // Note
                TextField(
                  controller: noteCtrl,
                  style: TextStyle(fontFamily: VaultTheme.fontFamily, fontSize: 14, color: primaryText),
                  decoration: AdaptiveFormModalShell.inputDecoration(
                    ctx,
                    labelText: isThai ? 'บันทึกช่วยจำ (Note)' : 'Note',
                  ),
                ),
              ],
            ),
            footer: AdaptiveFormFooter(
              cancelLabel: isThai ? 'ยกเลิก' : 'Cancel',
              submitLabel: isThai ? 'บันทึก' : 'Save',
              onCancel: () => Navigator.pop(dlgCtx, false),
              onSubmit: () {
                final q = Decimal.tryParse(qtyCtrl.text.trim());
                final p = Decimal.tryParse(priceCtrl.text.trim());
                final fx = Decimal.tryParse(fxCtrl.text.trim());
                if (q == null || q <= Decimal.zero || p == null || p <= Decimal.zero || fx == null || fx <= Decimal.zero) {
                  return;
                }
                Navigator.pop(dlgCtx, true);
              },
            ),
          );
        },
      ),
      );

      if (updated == true && mounted) {
        final q = Decimal.parse(qtyCtrl.text.trim());
        final p = Decimal.parse(priceCtrl.text.trim());
        final pSatang = (p * Decimal.fromInt(100)).round().toBigInt().toInt();
        final fx = Decimal.parse(fxCtrl.text.trim());
        final feeSatang = Money.tryParse(feeCtrl.text.trim().replaceAll(',', ''))?.satang ?? 0;

        await invDao.updateBuyLotAndTransaction(
          lotId: lot.id,
          buyDate: editDate,
          quantity: q,
          priceOriginalSatang: pSatang,
          pricePerUnitOriginal: p,
          fxRate: fx,
          feeThbSatang: feeSatang,
          note: noteCtrl.text.trim().isEmpty ? null : noteCtrl.text.trim(),
        );

        ref.read(transactionsVersionProvider.notifier).state++;
        setState(() {});

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(isThai ? 'อัปเดตข้อมูล Lot และคำนวณ FIFO ใหม่สำเร็จ' : 'Updated Lot and recalculated FIFO successfully'),
              duration: const Duration(seconds: 3),
            ),
          );
        }
      }
    } finally {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        qtyCtrl.dispose();
        priceCtrl.dispose();
        fxCtrl.dispose();
        feeCtrl.dispose();
        noteCtrl.dispose();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = VaultTheme.isDark(context);
    final bg = VaultTheme.background(context);
    final surface = VaultTheme.surface(context);
    final surfaceSubtle = VaultTheme.surfaceSubtle(context);
    final border = VaultTheme.border(context);
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final mutedText = VaultTheme.mutedText(context);
    final positive = VaultTheme.positive(context);
    final negative = VaultTheme.negative(context);
    final accent = VaultTheme.accent(context);
    final invDao = ref.watch(investmentsDaoProvider);
    final asset = widget.asset;
    final hairlineColor = border.withValues(alpha: isDark ? 0.45 : 0.7);

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: surface,
        foregroundColor: primaryText,
        title: Text(
          'ตรวจสอบ Lot: ${asset.symbol}',
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: primaryText,
          ),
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
            child: FutureBuilder<List<InvestmentLot>>(
              future: invDao.getAllLotsForAsset(asset.id),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return Center(child: CircularProgressIndicator(color: accent));
                }

                final lots = snapshot.data ?? [];
                if (lots.isEmpty) {
                  return Center(
                    child: Text(
                      'ยังไม่มีประวัติการซื้อ Lot สำหรับ ${asset.symbol}',
                      style: TextStyle(fontFamily: VaultTheme.fontFamily, color: secondaryText),
                    ),
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  itemCount: lots.length,
                  separatorBuilder: (_, _) => Divider(height: 24, thickness: 0.7, color: hairlineColor),
                  itemBuilder: (context, index) {
                    final lot = lots[index];
                    final totalCostMoney = Money(lot.totalCostThbSatang);
                    final remCostMoney = Money(lot.remainingCostThbSatang);
                    final costUnitMoney = Money(lot.costPerUnitOriginalSatang);

                    Color statusColor;
                    String statusLabel;
                    if (lot.status == 'closed') {
                      statusColor = mutedText;
                      statusLabel = 'ปิดแล้ว (ขายหมดแล้ว)';
                    } else if (lot.status == 'partially_closed') {
                      statusColor = isDark ? const Color(0xFFFBBF24) : Colors.orange.shade800;
                      statusLabel = 'ขายบางส่วน';
                    } else {
                      statusColor = positive;
                      statusLabel = 'เปิดอยู่ (ยังไม่ขาย)';
                    }

                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Header: Lot ID + Status + Date + Edit Action
                          Row(
                            children: [
                              Text(
                                'Lot #${index + 1}',
                                style: TextStyle(
                                  fontFamily: VaultTheme.fontFamily,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                  color: primaryText,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: statusColor.withValues(alpha: isDark ? 0.20 : 0.12),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    statusLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: VaultTheme.fontFamily,
                                      color: statusColor,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                DateFormat('d MMM yyyy').format(lot.buyDate),
                                style: TextStyle(
                                  fontFamily: VaultTheme.fontFamily,
                                  fontSize: 12.5,
                                  color: secondaryText,
                                ),
                              ),
                              const SizedBox(width: 4),
                              IconButton(
                                icon: Icon(Icons.edit_outlined, size: 19, color: accent),
                                tooltip: 'แก้ไขรายการซื้อ Lot นี้',
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.all(4),
                                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                onPressed: () => _showEditLotDialog(lot),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),

                          // Details Grid
                          Row(
                            children: [
                              Expanded(
                                child: _detailItem(context, 'จำนวนที่ซื้อ', '${lot.quantity} หน่วย'),
                              ),
                              Expanded(
                                child: _detailItem(context, 'คงเหลือ', '${lot.remainingQuantity} หน่วย'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: _detailItem(
                                  context,
                                  'ราคาซื้อ',
                                  '${lot.pricePerUnitOriginal ?? costUnitMoney.toDecimal.toString()} ${asset.currencyCode}',
                                ),
                              ),
                              Expanded(
                                child: _detailItem(context, 'เรต FX วันซื้อ', '${lot.fxRate} ฿/${asset.currencyCode}'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: _detailItem(context, 'ต้นทุนรวมดั้งเดิม', totalCostMoney.format(symbol: '฿')),
                              ),
                              Expanded(
                                child: _detailItem(context, 'ต้นทุนคงเหลือ', remCostMoney.format(symbol: '฿')),
                              ),
                            ],
                          ),

                          // Sales consumptions from this lot
                          FutureBuilder<List<InvestmentSale>>(
                            future: invDao.getSalesForLot(lot.id),
                            builder: (context, salesSnap) {
                              final sales = salesSnap.data ?? [];
                              if (sales.isEmpty) return const SizedBox.shrink();

                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const SizedBox(height: 12),
                                  Text(
                                    'ประวัติการตัดขายจาก Lot นี้:',
                                    style: TextStyle(
                                      fontFamily: VaultTheme.fontFamily,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12.5,
                                      color: accent,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  ...sales.map((s) {
                                    final pGain = Money(s.priceGainLossThbSatang);
                                    final fxGain = Money(s.fxGainLossThbSatang);
                                    final netGain = Money(s.realizedGainLossThbSatang);
                                    final isProfit = s.realizedGainLossThbSatang >= 0;

                                    return Container(
                                      margin: const EdgeInsets.only(bottom: 6),
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                      decoration: BoxDecoration(
                                        color: surfaceSubtle.withValues(alpha: isDark ? 0.55 : 0.45),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: border.withValues(alpha: isDark ? 0.4 : 0.6),
                                          width: 0.6,
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  'ตัดขาย: ${s.quantitySold} หน่วย (${DateFormat("d MMM yyyy").format(s.sellDate)})',
                                                  overflow: TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontFamily: VaultTheme.fontFamily,
                                                    fontWeight: FontWeight.w600,
                                                    fontSize: 13,
                                                    color: primaryText,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Text(
                                                isProfit ? '+${netGain.format(symbol: '฿')}' : netGain.format(symbol: '฿'),
                                                style: VaultTheme.tabular(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 13,
                                                  color: isProfit ? positive : negative,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            'Price P&L: ${pGain.format(symbol: '฿')}  |  FX P&L: ${fxGain.format(symbol: '฿')}  |  ค่าธรรมเนียม: ${Money(s.feeThbSatang).format(symbol: '฿')}',
                                            style: VaultTheme.tabular(fontSize: 11, color: secondaryText),
                                          ),
                                        ],
                                      ),
                                    );
                                  }),
                                ],
                              );
                            },
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _detailItem(BuildContext context, String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 11,
            color: VaultTheme.secondaryText(context),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: VaultTheme.tabular(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: VaultTheme.primaryText(context),
          ),
        ),
      ],
    );
  }
}
