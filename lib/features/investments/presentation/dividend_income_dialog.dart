import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/database/daos/investments_dao.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/money/money.dart';
import '../../../../core/money/wht_calculator.dart';
import '../../../../core/theme/vault_theme.dart';
import '../../../../core/widgets/adaptive_form_modal.dart';
import '../../../../core/widgets/wht_quick_rate_chips.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../core/widgets/app_dropdown.dart';

class DividendIncomeDialog extends ConsumerStatefulWidget {
  final Asset? initialAsset;
  final InvestmentIncomeRecord? incomeToEdit;

  const DividendIncomeDialog({
    super.key,
    this.initialAsset,
    this.incomeToEdit,
  });

  static Future<bool?> show(
    BuildContext context, {
    Asset? initialAsset,
    InvestmentIncomeRecord? incomeToEdit,
  }) {
    return Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) => DividendIncomeDialog(
          initialAsset: initialAsset,
          incomeToEdit: incomeToEdit,
        ),
      ),
    );
  }

  @override
  ConsumerState<DividendIncomeDialog> createState() => _DividendIncomeDialogState();
}

class _DividendIncomeDialogState extends ConsumerState<DividendIncomeDialog> {
  final _formKey = GlobalKey<FormState>();

  List<Asset> _assets = [];
  List<Account> _accounts = [];
  bool _isLoading = true;
  Decimal _latestUsdFx = Decimal.parse('35.000000');

  String? _selectedAssetId;
  String? _selectedAccountId;
  String _incomeType = 'dividend';
  late DateTime _incomeDate;

  late TextEditingController _grossAmountController;
  late TextEditingController _taxController;
  late TextEditingController _fxRateController;
  late TextEditingController _noteController;

  String _currency = 'THB';
  bool _isForeignIncome = false;
  bool _userEditedTax = false;
  int? _manualWhtRate;

  bool get _isEditMode => widget.incomeToEdit != null;

  @override
  void initState() {
    super.initState();
    final editing = widget.incomeToEdit;
    _incomeDate = editing?.incomeDate.toLocal() ?? DateTime.now();
    _incomeType = editing?.incomeType ?? 'dividend';
    _currency = editing?.currencyCode ?? 'THB';
    _isForeignIncome = editing?.isForeignIncome ?? false;

    _grossAmountController = TextEditingController(
      text: editing != null
          ? Money(editing.grossAmountOriginalSatang).toDecimal.toStringAsFixed(2)
          : '',
    );
    _fxRateController = TextEditingController(
      text: editing != null ? editing.fxRate.toString() : '1.000000',
    );
    _taxController = TextEditingController();
    _noteController = TextEditingController(text: editing?.note ?? '');

    if (editing != null) {
      _userEditedTax = true;
      final fx = editing.fxRate > Decimal.zero ? editing.fxRate : Decimal.one;
      final taxOrigSatang = editing.currencyCode == 'THB'
          ? editing.withholdingTaxThbSatang
          : (Decimal.fromInt(editing.withholdingTaxThbSatang) / fx)
              .toDecimal(scaleOnInfinitePrecision: 4)
              .round()
              .toBigInt()
              .toInt();
      if (taxOrigSatang > 0) {
        _taxController.text = Money(taxOrigSatang).toDecimal.toStringAsFixed(2);
      }
    }

    _loadData();
  }

  Future<void> _loadData() async {
    final invDao = ref.read(investmentsDaoProvider);
    final accDao = ref.read(accountsDaoProvider);

    final assets = await invDao.getAssets();
    final accounts = await accDao.getActiveAccounts();
    final latestFx = await invDao.getLatestUsdFxRate();

    if (!mounted) return;

    setState(() {
      _assets = assets;
      _accounts = accounts;
      _latestUsdFx = latestFx;
      _isLoading = false;

      final editing = widget.incomeToEdit;
      if (editing != null) {
        _selectedAssetId = _assets.any((a) => a.id == editing.assetId)
            ? editing.assetId
            : (_assets.isNotEmpty ? _assets.first.id : null);
        _selectedAccountId = (editing.accountId != null &&
                _accounts.any((a) => a.id == editing.accountId))
            ? editing.accountId
            : (_accounts.isNotEmpty ? _accounts.first.id : null);
      } else {
        Asset? currentAsset = widget.initialAsset;
        if (currentAsset == null && _assets.isNotEmpty) {
          currentAsset = _assets.first;
        }
        if (currentAsset != null) {
          _applyAsset(currentAsset);
        }
      }
    });
  }

  void _applyAsset(Asset asset) {
    _selectedAssetId = asset.id;
    _currency = asset.currencyCode;
    _isForeignIncome = _currency != 'THB' ||
        asset.assetType == 'foreign_stock' ||
        asset.assetType == 'etf';

    if (_currency == 'USD') {
      _fxRateController.text = _latestUsdFx.toString();
    } else if (_currency == 'THB') {
      _fxRateController.text = '1.000000';
    }

    if (asset.defaultAccountId.isNotEmpty &&
        _accounts.any((a) => a.id == asset.defaultAccountId)) {
      _selectedAccountId = asset.defaultAccountId;
    } else if (_currency != 'THB') {
      final foreignAcc = _accounts
          .where((a) =>
              a.currencyCode == _currency ||
              a.accountType == 'offshore' ||
              a.accountType == 'fcd')
          .firstOrNull;
      _selectedAccountId =
          foreignAcc?.id ?? (_accounts.isNotEmpty ? _accounts.first.id : null);
    } else {
      final thbAcc = _accounts
          .where((a) => a.currencyCode == 'THB' && a.accountType == 'bank')
          .firstOrNull;
      _selectedAccountId =
          thbAcc?.id ?? (_accounts.isNotEmpty ? _accounts.first.id : null);
    }

    if (!_isEditMode || _manualWhtRate != null) {
      _recalculateTax();
    }
  }

  void _recalculateTax({bool forceAutoRate = false}) {
    final grossMoney =
        Money.tryParse(_grossAmountController.text.trim().replaceAll(',', ''));
    if (grossMoney == null || grossMoney.satang <= 0) return;

    if (!forceAutoRate && _isEditMode && _manualWhtRate == null && _userEditedTax) {
      return;
    }
    if (!forceAutoRate && _userEditedTax && _manualWhtRate == null) {
      return;
    }

    final ratePct = _manualWhtRate ?? (_isForeignIncome ? 15 : 10);
    final taxSatang = WhtCalculator.computeWhtSatang(
      baseSatang: grossMoney.satang,
      ratePercent: ratePct,
    );
    _taxController.text = Money(taxSatang).toDecimal.toStringAsFixed(2);
  }

  @override
  void dispose() {
    _grossAmountController.dispose();
    _taxController.dispose();
    _fxRateController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _onGrossChanged() {
    _recalculateTax();
    setState(() {});
  }

  Future<void> _pickIncomeDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _incomeDate,
      firstDate: DateTime(2015),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null && mounted) {
      setState(() {
        _incomeDate = DateTime(
          picked.year,
          picked.month,
          picked.day,
          _incomeDate.hour,
          _incomeDate.minute,
        );
      });
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedAssetId == null || _selectedAccountId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('กรุณาเลือกสินทรัพย์และบัญชีรับเงิน')),
      );
      return;
    }

    final grossSatang =
        Money.tryParse(_grossAmountController.text.trim().replaceAll(',', ''))
                ?.satang ??
            0;
    if (grossSatang <= 0) return;

    final taxSatang =
        Money.tryParse(_taxController.text.trim().replaceAll(',', ''))?.satang ??
            0;

    final fxRate =
        Decimal.tryParse(_fxRateController.text.trim().replaceAll(',', '.')) ??
            Decimal.one;
    final grossThbSatang =
        (Decimal.fromInt(grossSatang) * fxRate).round().toBigInt().toInt();
    final taxThbSatang =
        (Decimal.fromInt(taxSatang) * fxRate).round().toBigInt().toInt();
    final netAmountThbSatang =
        WhtCalculator.computeNetSatang(grossSatang: grossThbSatang, whtSatang: taxThbSatang);

    final invDao = ref.read(investmentsDaoProvider);
    final noteText =
        _noteController.text.trim().isEmpty ? null : _noteController.text.trim();

    if (_isEditMode) {
      await invDao.updateInvestmentIncome(
        incomeId: widget.incomeToEdit!.id,
        assetId: _selectedAssetId!,
        accountId: _selectedAccountId!,
        incomeType: _incomeType,
        incomeDate: _incomeDate,
        grossAmountOriginalSatang: grossSatang,
        currencyCode: _currency,
        fxRate: fxRate,
        withholdingTaxThbSatang: taxThbSatang,
        dividendTaxCreditSatang:
            _isForeignIncome ? 0 : widget.incomeToEdit!.dividendTaxCreditSatang,
        netAmountThbSatang: netAmountThbSatang,
        isForeignIncome: _isForeignIncome,
        note: noteText,
      );
    } else {
      await invDao.recordInvestmentIncome(
        assetId: _selectedAssetId!,
        accountId: _selectedAccountId!,
        incomeType: _incomeType,
        incomeDate: _incomeDate,
        grossAmountOriginalSatang: grossSatang,
        currencyCode: _currency,
        fxRate: fxRate,
        withholdingTaxThbSatang: taxThbSatang,
        dividendTaxCreditSatang: 0,
        netAmountThbSatang: netAmountThbSatang,
        isForeignIncome: _isForeignIncome,
        note: noteText,
      );
    }

    ref.read(transactionsVersionProvider.notifier).state++;

    if (mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDark = VaultTheme.isDark(context);
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final bg = VaultTheme.background(context);
    final surface = VaultTheme.surface(context);
    final surfaceSubtle = VaultTheme.surfaceSubtle(context);
    final border = VaultTheme.border(context);
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final accent = VaultTheme.accent(context);
    final positive = VaultTheme.positive(context);

    final grossSatang =
        Money.tryParse(_grossAmountController.text.trim().replaceAll(',', ''))
                ?.satang ??
            0;
    final taxSatang =
        Money.tryParse(_taxController.text.trim().replaceAll(',', ''))?.satang ??
            0;
    final fx =
        Decimal.tryParse(_fxRateController.text.trim().replaceAll(',', '.')) ??
            Decimal.one;
    final netOrigSatang = WhtCalculator.computeNetSatang(
      grossSatang: grossSatang,
      whtSatang: taxSatang,
    );
    final netThbSatang =
        (Decimal.fromInt(netOrigSatang) * fx).round().toBigInt().toInt();
    final moneyPreview = Money(netThbSatang > 0 ? netThbSatang : 0);

    final rateChoices = _isForeignIncome
        ? WhtCalculator.foreignDividendRatePercents
        : WhtCalculator.defaultRatePercents;

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: surface,
        foregroundColor: primaryText,
        title: Text(
          _isEditMode
              ? (l10n?.invDividendEditTitle ??
                  (isThai ? 'แก้ไขเงินปันผล / ดอกเบี้ย' : 'Edit Dividend / Interest'))
              : (l10n?.recordDividendInterest ??
                  (isThai ? 'บันทึกเงินปันผล/ดอกเบี้ย' : 'Record Dividend / Interest')),
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: primaryText,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(
            height: 1,
            thickness: 0.6,
            color: border.withValues(alpha: isDark ? 0.45 : 0.7),
          ),
        ),
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: accent))
          : SafeArea(
              top: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // 1. Asset
                          AppDropdownFormField<String>(
                            isExpanded: true,
                            dropdownColor: surface,
                            style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 14),
                            decoration: AdaptiveFormModalShell.inputDecoration(
                              context,
                              labelText: isThai ? 'สินทรัพย์ *' : 'Asset *',
                            ),
                            initialValue: _selectedAssetId,
                            items: _assets.map((a) {
                              return DropdownMenuItem(
                                value: a.id,
                                child: Text('${a.symbol} - ${a.name} (${a.currencyCode})', overflow: TextOverflow.ellipsis),
                              );
                            }).toList(),
                            onChanged: (val) {
                              if (val != null) {
                                final match = _assets.firstWhere((a) => a.id == val);
                                setState(() {
                                  _applyAsset(match);
                                });
                              }
                            },
                          ),
                          const SizedBox(height: 12),

                          // 2. Account
                          AppDropdownFormField<String>(
                            isExpanded: true,
                            dropdownColor: surface,
                            style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 14),
                            decoration: AdaptiveFormModalShell.inputDecoration(
                              context,
                              labelText: isThai ? 'รับเงินสุทธิเข้าบัญชี *' : 'Deposit Account *',
                            ),
                            initialValue: _selectedAccountId,
                            items: _accounts.map((a) {
                              return DropdownMenuItem(
                                value: a.id,
                                child: Text('${a.name} (${a.currencyCode})', overflow: TextOverflow.ellipsis),
                              );
                            }).toList(),
                            onChanged: (val) => setState(() => _selectedAccountId = val),
                          ),
                          const SizedBox(height: 12),

                          // 3. Income Type
                          AppDropdownFormField<String>(
                            isExpanded: true,
                            dropdownColor: surface,
                            style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 14),
                            decoration: AdaptiveFormModalShell.inputDecoration(
                              context,
                              labelText: isThai ? 'ประเภทรายได้' : 'Income Type',
                            ),
                            initialValue: _incomeType,
                            items: [
                              DropdownMenuItem(value: 'dividend', child: Text(isThai ? 'เงินปันผล (Dividend)' : 'Dividend')),
                              DropdownMenuItem(value: 'interest', child: Text(isThai ? 'ดอกเบี้ย (Interest)' : 'Interest')),
                              DropdownMenuItem(value: 'bond_coupon', child: Text(isThai ? 'คูปองพันธบัตร / หุ้นกู้' : 'Bond Coupon')),
                              DropdownMenuItem(value: 'other', child: Text(isThai ? 'อื่นๆ (Other)' : 'Other')),
                            ],
                            onChanged: (val) => setState(() => _incomeType = val ?? 'dividend'),
                          ),
                          const SizedBox(height: 12),

                          // 4. Payout Date Picker (CE year per project rules)
                          InkWell(
                            key: const Key('dividend_date_picker_btn'),
                            borderRadius: BorderRadius.circular(12),
                            onTap: _pickIncomeDate,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                              decoration: BoxDecoration(
                                color: surfaceSubtle.withValues(alpha: isDark ? 0.5 : 0.45),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: border.withValues(alpha: 0.75),
                                  width: 0.8,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.calendar_today_rounded, size: 17, color: accent),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          l10n?.invDividendDateLabel ??
                                              (isThai ? 'วันที่รับปันผล / ดอกเบี้ย' : 'Payout Date'),
                                          style: TextStyle(
                                            fontFamily: VaultTheme.fontFamily,
                                            fontSize: 11,
                                            color: secondaryText,
                                          ),
                                        ),
                                        const SizedBox(height: 1),
                                        Text(
                                          DateFormat('d MMM yyyy').format(_incomeDate),
                                          style: TextStyle(
                                            fontFamily: VaultTheme.fontFamily,
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            color: primaryText,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(Icons.edit_calendar_rounded, size: 18, color: secondaryText),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),

                          // 5. Gross Amount & FX Rate
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 2,
                                child: TextFormField(
                                  controller: _grossAmountController,
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*'))],
                                  style: VaultTheme.tabular(fontSize: 14, fontWeight: FontWeight.w600, color: primaryText),
                                  decoration: AdaptiveFormModalShell.inputDecoration(
                                    context,
                                    labelText: isThai
                                        ? 'ยอดรวมก่อนหักภาษี ($_currency) *'
                                        : 'Gross Amount ($_currency) *',
                                    hintText: '1000.00',
                                  ),
                                  validator: (val) {
                                    if (val == null || val.trim().isEmpty) {
                                      return isThai ? 'กรุณาระบุยอดรวม' : 'Required';
                                    }
                                    final m = Money.tryParse(val.trim().replaceAll(',', ''));
                                    if (m == null || m.satang <= 0) return '> 0';
                                    return null;
                                  },
                                  onChanged: (_) => _onGrossChanged(),
                                ),
                              ),
                              if (_currency != 'THB') ...[
                                const SizedBox(width: 8),
                                Expanded(
                                  flex: 1,
                                  child: TextFormField(
                                    controller: _fxRateController,
                                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*'))],
                                    style: VaultTheme.tabular(fontSize: 14, color: primaryText),
                                    decoration: AdaptiveFormModalShell.inputDecoration(
                                      context,
                                      labelText: isThai ? 'เรต FX *' : 'FX Rate *',
                                    ),
                                    onChanged: (_) => setState(() {}),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 12),

                          // 6. Withholding Tax + Quick Rate Chips
                          TextFormField(
                            key: const Key('dividend_wht_field'),
                            controller: _taxController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*'))],
                            style: VaultTheme.tabular(fontSize: 14, color: primaryText),
                            decoration: AdaptiveFormModalShell.inputDecoration(
                              context,
                              labelText: isThai
                                  ? 'ภาษีหัก ณ ที่จ่าย ($_currency)'
                                  : 'Withholding Tax ($_currency)',
                              hintText: '100.00',
                              helperText: _isForeignIncome
                                  ? (isThai ? 'อัตราปกติ 15% สำหรับหุ้นต่างประเทศ' : 'Standard 15% for foreign stocks')
                                  : (isThai ? 'อัตราปกติ 10% สำหรับหุ้นไทย' : 'Standard 10% for Thai stocks'),
                            ),
                            onChanged: (_) {
                              _userEditedTax = true;
                              _manualWhtRate = null;
                              setState(() {});
                            },
                          ),
                          WhtQuickRateChips(
                            baseSatang: grossSatang,
                            currentWhtSatang: taxSatang,
                            rates: rateChoices,
                            onSelectRate: (rate, computedSatang) {
                              _userEditedTax = true;
                              _manualWhtRate = rate;
                              _taxController.text =
                                  Money(computedSatang).toDecimal.toStringAsFixed(2);
                              setState(() {});
                            },
                          ),
                          const SizedBox(height: 8),

                          // 7. Checkbox: Is Foreign Income
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            activeColor: accent,
                            title: Text(
                              isThai
                                  ? 'เป็นเงินได้จากต่างประเทศ (Foreign Income)'
                                  : 'Foreign Income',
                              style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 13.5, fontWeight: FontWeight.w600),
                            ),
                            subtitle: Text(
                              _isForeignIncome
                                  ? (isThai
                                      ? 'ภาษี 15% หัก ณ ต่างประเทศ (ภาษีไทยจะประเมินเมื่อนำเงินกลับเข้าประเทศ)'
                                      : '15% withheld offshore (Thai tax assessed upon remittance)')
                                  : (isThai
                                      ? 'ภาษี 10% หัก ณ ที่จ่ายไทย (สามารถเลือก Final Tax หรือนำไปยื่นรวมปลายปีได้)'
                                      : '10% Thai WHT (Final Tax or annual tax credit)'),
                              style: TextStyle(fontFamily: VaultTheme.fontFamily, fontSize: 12, color: secondaryText),
                            ),
                            value: _isForeignIncome,
                            onChanged: (val) {
                              setState(() {
                                _isForeignIncome = val ?? false;
                                if (!_isEditMode) {
                                  _manualWhtRate = null;
                                  _userEditedTax = false;
                                  _recalculateTax(forceAutoRate: true);
                                }
                              });
                            },
                          ),
                          const SizedBox(height: 8),

                          // 8. Boardless Net Preview
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            decoration: BoxDecoration(
                              color: positive.withValues(alpha: isDark ? 0.14 : 0.08),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: positive.withValues(alpha: isDark ? 0.45 : 0.30),
                                width: 0.85,
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    isThai ? 'ยอดเงินสุทธิเข้าบัญชี (THB)' : 'Net Received (THB)',
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: VaultTheme.fontFamily,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13.5,
                                      color: primaryText,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  moneyPreview.format(symbol: '฿'),
                                  style: VaultTheme.tabular(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 16,
                                    color: positive,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),

                          // 9. Note
                          TextFormField(
                            controller: _noteController,
                            style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 14),
                            decoration: AdaptiveFormModalShell.inputDecoration(
                              context,
                              labelText: isThai ? 'บันทึกช่วยจำ (Note)' : 'Note',
                              hintText: isThai ? 'เช่น เงินปันผลประจำไตรมาส 1/2026' : 'e.g. Q1 2026 dividend',
                            ),
                          ),
                          const SizedBox(height: 24),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
      bottomNavigationBar: SafeArea(
        child: Container(
          decoration: BoxDecoration(
            color: surface,
            border: Border(top: BorderSide(color: border.withValues(alpha: 0.65), width: 0.6)),
          ),
          child: Center(
            heightFactor: 1.0,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: accent,
                      foregroundColor: isDark ? const Color(0xFF161311) : Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: _isLoading ? null : _submit,
                    child: Text(
                      _isEditMode
                          ? (l10n?.invDividendSaveChanges ??
                              (isThai ? 'บันทึกการแก้ไข' : 'Save Changes'))
                          : (isThai ? 'บันทึกเงินปันผล' : 'Record Dividend'),
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
