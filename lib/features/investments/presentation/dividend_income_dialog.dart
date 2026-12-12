import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/vault_theme.dart';
import '../../../../core/widgets/adaptive_form_modal.dart';
import '../../../core/widgets/app_dropdown.dart';

class DividendIncomeDialog extends ConsumerStatefulWidget {
  final Asset? initialAsset;

  const DividendIncomeDialog({super.key, this.initialAsset});

  static Future<bool?> show(BuildContext context, {Asset? initialAsset}) {
    return Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) => DividendIncomeDialog(initialAsset: initialAsset),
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

  @override
  void initState() {
    super.initState();
    _incomeDate = DateTime.now();

    _grossAmountController = TextEditingController();
    _taxController = TextEditingController();
    _fxRateController = TextEditingController(text: '1.000000');
    _noteController = TextEditingController();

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

      // Select initial asset
      Asset? currentAsset = widget.initialAsset;
      if (currentAsset == null && _assets.isNotEmpty) {
        currentAsset = _assets.first;
      }

      if (currentAsset != null) {
        _applyAsset(currentAsset);
      }
    });
  }

  void _applyAsset(Asset asset) {
    _selectedAssetId = asset.id;
    _currency = asset.currencyCode;
    _isForeignIncome = _currency != 'THB' || asset.assetType == 'foreign_stock' || asset.assetType == 'etf';

    if (_currency == 'USD') {
      _fxRateController.text = _latestUsdFx.toString();
    } else if (_currency == 'THB') {
      _fxRateController.text = '1.000000';
    }

    // Pick matching account
    if (asset.defaultAccountId.isNotEmpty && _accounts.any((a) => a.id == asset.defaultAccountId)) {
      _selectedAccountId = asset.defaultAccountId;
    } else if (_currency != 'THB') {
      final foreignAcc = _accounts.where((a) => a.currencyCode == _currency || a.accountType == 'offshore' || a.accountType == 'fcd').firstOrNull;
      _selectedAccountId = foreignAcc?.id ?? (_accounts.isNotEmpty ? _accounts.first.id : null);
    } else {
      final thbAcc = _accounts.where((a) => a.currencyCode == 'THB' && a.accountType == 'bank').firstOrNull;
      _selectedAccountId = thbAcc?.id ?? (_accounts.isNotEmpty ? _accounts.first.id : null);
    }

    _recalculateTax();
  }

  void _recalculateTax() {
    final grossMoney = Money.tryParse(_grossAmountController.text.trim().replaceAll(',', ''));
    if (grossMoney != null && grossMoney.satang > 0) {
      // 10% for Thai stocks, 15% for Foreign stocks (exact Decimal / integer satang math)
      final ratePct = _isForeignIncome ? 15 : 10;
      final taxSatang = ((grossMoney.satang * ratePct) + 50) ~/ 100;
      _taxController.text = (Decimal.fromInt(taxSatang) / Decimal.fromInt(100))
          .toDecimal()
          .toStringAsFixed(2);
    }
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

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedAssetId == null || _selectedAccountId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('กรุณาเลือกสินทรัพย์และบัญชีรับเงิน')),
      );
      return;
    }

    final grossSatang = Money.tryParse(_grossAmountController.text.trim().replaceAll(',', ''))?.satang ?? 0;
    if (grossSatang <= 0) return;

    final taxSatang = Money.tryParse(_taxController.text.trim().replaceAll(',', ''))?.satang ?? 0;

    final fxRate = Decimal.tryParse(_fxRateController.text.trim().replaceAll(',', '.')) ?? Decimal.one;
    final grossThbSatang = (Decimal.fromInt(grossSatang) * fxRate).round().toBigInt().toInt();
    final taxThbSatang = (Decimal.fromInt(taxSatang) * fxRate).round().toBigInt().toInt();
    final netAmountThbSatang = grossThbSatang - taxThbSatang;

    final invDao = ref.read(investmentsDaoProvider);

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
      note: _noteController.text.trim().isEmpty ? null : _noteController.text.trim(),
    );

    // Refresh version counter
    ref.read(transactionsVersionProvider.notifier).state++;

    if (mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = VaultTheme.isDark(context);
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final bg = VaultTheme.background(context);
    final surface = VaultTheme.surface(context);
    final border = VaultTheme.border(context);
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final accent = VaultTheme.accent(context);
    final positive = VaultTheme.positive(context);

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: surface,
        foregroundColor: primaryText,
        title: Text(
          isThai ? 'บันทึกเงินปันผล/ดอกเบี้ย' : 'Record Dividend / Interest',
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
                              labelText: 'สินทรัพย์ *',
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
                              labelText: 'รับเงินสุทธิเข้าบัญชี *',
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
                              labelText: 'ประเภทรายได้',
                            ),
                            initialValue: _incomeType,
                            items: const [
                              DropdownMenuItem(value: 'dividend', child: Text('เงินปันผล (Dividend)')),
                              DropdownMenuItem(value: 'interest', child: Text('ดอกเบี้ย (Interest)')),
                              DropdownMenuItem(value: 'bond_coupon', child: Text('คูปองพันธบัตร / หุ้นกู้')),
                              DropdownMenuItem(value: 'other', child: Text('อื่นๆ (Other)')),
                            ],
                            onChanged: (val) => setState(() => _incomeType = val ?? 'dividend'),
                          ),
                          const SizedBox(height: 12),

                          // 4. Gross Amount & FX Rate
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
                                    labelText: 'ยอดรวมก่อนหักภาษี ($_currency) *',
                                    hintText: 'เช่น 1000.00',
                                  ),
                                  validator: (val) {
                                    if (val == null || val.trim().isEmpty) return 'กรุณาระบุยอดรวม';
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
                                      labelText: 'เรต FX *',
                                      helperText: 'อัปเดตล่าสุด',
                                    ),
                                    onChanged: (_) => setState(() {}),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 12),

                          // 5. Withholding Tax
                          TextFormField(
                            controller: _taxController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*'))],
                            style: VaultTheme.tabular(fontSize: 14, color: primaryText),
                            decoration: AdaptiveFormModalShell.inputDecoration(
                              context,
                              labelText: 'ภาษีหัก ณ ที่จ่าย ($_currency)',
                              hintText: 'เช่น 100.00',
                              helperText: _isForeignIncome ? 'อัตรา 15% สำหรับหุ้นต่างประเทศ' : 'อัตรา 10% สำหรับหุ้นไทย',
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                          const SizedBox(height: 8),

                          // 6. Checkbox: Is Foreign Income
                          CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            activeColor: accent,
                            title: Text(
                              'เป็นเงินได้จากต่างประเทศ (Foreign Income)',
                              style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 13.5, fontWeight: FontWeight.w600),
                            ),
                            subtitle: Text(
                              _isForeignIncome
                                  ? 'ภาษี 15% หัก ณ ต่างประเทศ (ภาษีไทยจะประเมินเมื่อนำเงินกลับเข้าประเทศ)'
                                  : 'ภาษี 10% หัก ณ ที่จ่ายไทย (สามารถเลือก Final Tax หรือนำไปยื่นรวมปลายปีได้)',
                              style: TextStyle(fontFamily: VaultTheme.fontFamily, fontSize: 12, color: secondaryText),
                            ),
                            value: _isForeignIncome,
                            onChanged: (val) {
                              setState(() {
                                _isForeignIncome = val ?? false;
                                _recalculateTax();
                              });
                            },
                          ),
                          const SizedBox(height: 8),

                          // 7. Net preview (exact satang math)
                          Builder(
                            builder: (context) {
                              final grossSatang = Money.tryParse(_grossAmountController.text.trim().replaceAll(',', ''))?.satang ?? 0;
                              final taxSatang = Money.tryParse(_taxController.text.trim().replaceAll(',', ''))?.satang ?? 0;
                              final fx = Decimal.tryParse(_fxRateController.text.trim().replaceAll(',', '.')) ?? Decimal.one;

                              final netOrigSatang = grossSatang - taxSatang;
                              final netThbSatang = (Decimal.fromInt(netOrigSatang) * fx).round().toBigInt().toInt();
                              final moneyPreview = Money(netThbSatang > 0 ? netThbSatang : 0);

                              return Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: positive.withValues(alpha: isDark ? 0.14 : 0.08),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: positive.withValues(alpha: isDark ? 0.45 : 0.30),
                                    width: 0.85,
                                  ),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        isThai ? 'ยอดเงินสุทธิเข้าบัญชี (THB):' : 'Net Received (THB):',
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontFamily: VaultTheme.fontFamily,
                                          fontWeight: FontWeight.bold,
                                          color: primaryText,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      moneyPreview.format(symbol: '฿'),
                                      style: VaultTheme.tabular(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16,
                                        color: positive,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 10),

                          // 8. Note
                          TextFormField(
                            controller: _noteController,
                            style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 14),
                            decoration: AdaptiveFormModalShell.inputDecoration(
                              context,
                              labelText: 'บันทึกช่วยจำ (Note)',
                              hintText: 'เช่น เงินปันผลประจำไตรมาส 1/2026',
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
                      isThai ? 'บันทึกเงินปันผล' : 'Record Dividend',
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
