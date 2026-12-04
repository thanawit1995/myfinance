import 'dart:convert';
import 'package:drift/drift.dart' as drift;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/database/app_database.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/money/money.dart';
import '../../../core/theme/vault_theme.dart';
import '../../../core/widgets/adaptive_form_modal.dart';

class TaxRulesEditDialog extends ConsumerStatefulWidget {
  final int taxYear;
  final TaxRule? existingRule;
  final VoidCallback onSaved;
  final bool isBottomSheet;

  const TaxRulesEditDialog({
    super.key,
    required this.taxYear,
    this.existingRule,
    required this.onSaved,
    this.isBottomSheet = false,
  });

  static Future<void> show(
    BuildContext context, {
    required int taxYear,
    TaxRule? existingRule,
    required VoidCallback onSaved,
  }) {
    return showAdaptiveFormModal<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx, isBottomSheet) => TaxRulesEditDialog(
        taxYear: taxYear,
        existingRule: existingRule,
        onSaved: onSaved,
        isBottomSheet: isBottomSheet,
      ),
    );
  }

  @override
  ConsumerState<TaxRulesEditDialog> createState() => _TaxRulesEditDialogState();
}

class _TaxRulesEditDialogState extends ConsumerState<TaxRulesEditDialog> {
  late TextEditingController _personalCtrl;
  late TextEditingController _spouseCtrl;
  late TextEditingController _childCtrl;
  late TextEditingController _expenseRateCtrl;
  late TextEditingController _expenseMaxCtrl;
  late TextEditingController _medical406Ctrl;
  late TextEditingController _flat408Ctrl;
  late TextEditingController _socialSecurityCtrl;
  late TextEditingController _lifeInsuranceCtrl;
  late TextEditingController _healthInsuranceCtrl;
  late TextEditingController _thaiEsgCtrl;

  bool _isSaving = false;

  String _formatSatang(int satang) {
    return satang % 100 == 0 ? '${satang ~/ 100}' : Money(satang).toDecimal.toString();
  }

  int _parseSatang(TextEditingController ctrl, int fallbackSatang) {
    final m = Money.tryParse(ctrl.text.trim().replaceAll(',', ''));
    return (m != null && m.satang >= 0) ? m.satang : fallbackSatang;
  }

  @override
  void initState() {
    super.initState();
    final rule = widget.existingRule;

    final personalSatang = rule?.personalAllowanceSatang ?? 6000000;
    final spouseSatang = rule?.spouseAllowanceSatang ?? 6000000;
    final childSatang = rule?.childAllowanceSatang ?? 3000000;
    final expRate = rule?.expenseRatePercent ?? '50.0';
    final expMaxSatang = rule?.expenseMaxSatang ?? 10000000;
    final med406 = rule?.flatExpense406MedicalPercent ?? '60.0';
    final flat408 = rule?.flatExpense408Percent ?? '60.0';

    Map<String, dynamic> limits = {};
    if (rule != null && rule.deductionLimitsJson.isNotEmpty) {
      try {
        limits = jsonDecode(rule.deductionLimitsJson) as Map<String, dynamic>;
      } catch (_) {}
    }

    final ssSatang = (limits['socialSecurityMaxSatang'] as num?)?.toInt() ?? 900000;
    final lifeSatang = (limits['lifeInsuranceMaxSatang'] as num?)?.toInt() ?? 10000000;
    final healthSatang = (limits['healthInsuranceMaxSatang'] as num?)?.toInt() ?? 2500000;
    final thaiEsgSatang = (limits['thaiEsgMaxSatang'] as num?)?.toInt() ?? 30000000;

    _personalCtrl = TextEditingController(text: _formatSatang(personalSatang));
    _spouseCtrl = TextEditingController(text: _formatSatang(spouseSatang));
    _childCtrl = TextEditingController(text: _formatSatang(childSatang));
    _expenseRateCtrl = TextEditingController(text: expRate);
    _expenseMaxCtrl = TextEditingController(text: _formatSatang(expMaxSatang));
    _medical406Ctrl = TextEditingController(text: med406);
    _flat408Ctrl = TextEditingController(text: flat408);
    _socialSecurityCtrl = TextEditingController(text: _formatSatang(ssSatang));
    _lifeInsuranceCtrl = TextEditingController(text: _formatSatang(lifeSatang));
    _healthInsuranceCtrl = TextEditingController(text: _formatSatang(healthSatang));
    _thaiEsgCtrl = TextEditingController(text: _formatSatang(thaiEsgSatang));
  }

  @override
  void dispose() {
    _personalCtrl.dispose();
    _spouseCtrl.dispose();
    _childCtrl.dispose();
    _expenseRateCtrl.dispose();
    _expenseMaxCtrl.dispose();
    _medical406Ctrl.dispose();
    _flat408Ctrl.dispose();
    _socialSecurityCtrl.dispose();
    _lifeInsuranceCtrl.dispose();
    _healthInsuranceCtrl.dispose();
    _thaiEsgCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _isSaving = true);
    try {
      final personalSatang = _parseSatang(_personalCtrl, 6000000);
      final spouseSatang = _parseSatang(_spouseCtrl, 6000000);
      final childSatang = _parseSatang(_childCtrl, 3000000);
      final expRate = double.tryParse(_expenseRateCtrl.text.trim()) ?? 50.0;
      final expMaxSatang = _parseSatang(_expenseMaxCtrl, 10000000);
      final med406 = double.tryParse(_medical406Ctrl.text.trim()) ?? 60.0;
      final flat408 = double.tryParse(_flat408Ctrl.text.trim()) ?? 60.0;

      final ssSatang = _parseSatang(_socialSecurityCtrl, 900000);
      final lifeSatang = _parseSatang(_lifeInsuranceCtrl, 10000000);
      final healthSatang = _parseSatang(_healthInsuranceCtrl, 2500000);
      final thaiEsgSatang = _parseSatang(_thaiEsgCtrl, 30000000);

      final limits = {
        'socialSecurityMaxSatang': ssSatang,
        'lifeInsuranceMaxSatang': lifeSatang,
        'healthInsuranceMaxSatang': healthSatang,
        'lifeAndHealthInsuranceCombinedMaxSatang': 10000000,
        'thaiEsgMaxSatang': thaiEsgSatang,
        'rmfMaxSatang': 50000000,
        'ssfMaxSatang': 20000000,
        'providentFundMaxSatang': 50000000,
        'retirementGroupCombinedMaxSatang': 50000000,
        'homeLoanInterestMaxSatang': 10000000,
      };

      final defaultBrackets = widget.existingRule?.bracketsJson ?? '''[
  {"minSatang": 0, "maxSatang": 15000000, "ratePercent": 0.0},
  {"minSatang": 15000001, "maxSatang": 30000000, "ratePercent": 5.0},
  {"minSatang": 30000001, "maxSatang": 50000000, "ratePercent": 10.0},
  {"minSatang": 50000001, "maxSatang": 75000000, "ratePercent": 15.0},
  {"minSatang": 75000001, "maxSatang": 100000000, "ratePercent": 20.0},
  {"minSatang": 100000001, "maxSatang": 200000000, "ratePercent": 25.0},
  {"minSatang": 200000001, "maxSatang": 500000000, "ratePercent": 30.0},
  {"minSatang": 500000001, "maxSatang": null, "ratePercent": 35.0}
]''';

      final foreignRule = widget.existingRule?.foreignRemittanceRuleJson ?? '''{
  "residencyDaysThreshold": 180,
  "pre2024ExemptEnabled": true,
  "principalExemptEnabled": true
}''';

      final now = DateTime.now();
      final companion = TaxRulesCompanion(
        id: drift.Value(widget.existingRule?.id ?? 'tax-rule-${widget.taxYear}-custom'),
        taxYear: drift.Value(widget.taxYear),
        bracketsJson: drift.Value(defaultBrackets.trim()),
        personalAllowanceSatang: drift.Value(personalSatang),
        spouseAllowanceSatang: drift.Value(spouseSatang),
        childAllowanceSatang: drift.Value(childSatang),
        expenseRatePercent: drift.Value(expRate.toStringAsFixed(1)),
        expenseMaxSatang: drift.Value(expMaxSatang),
        flatExpense406MedicalPercent: drift.Value(med406.toStringAsFixed(1)),
        flatExpense408Percent: drift.Value(flat408.toStringAsFixed(1)),
        deductionLimitsJson: drift.Value(jsonEncode(limits)),
        foreignRemittanceRuleJson: drift.Value(foreignRule.trim()),
        isActive: const drift.Value(true),
        createdAt: drift.Value(widget.existingRule?.createdAt ?? now),
        updatedAt: drift.Value(now),
      );

      await ref.read(taxDaoProvider).insertOrUpdateTaxRule(companion);
      widget.onSaved();
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('เกิดข้อผิดพลาดในการบันทึก: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final isDark = VaultTheme.isDark(context);
    final warnColor = isDark ? Colors.amber.shade300 : Colors.amber.shade900;
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final beYear = widget.taxYear + 543;

    return AdaptiveFormModalShell(
      isBottomSheet: widget.isBottomSheet,
      title: isThai ? 'แก้ไขกฎและเพดานลดหย่อน' : 'Edit Tax Rules & Deductions',
      subtitle: isThai ? 'ปีภาษี ค.ศ. ${widget.taxYear} (พ.ศ. $beYear)' : 'Tax Year CE ${widget.taxYear} (B.E. $beYear)',
      leadingIcon: Icons.tune_rounded,
      maxDialogWidth: 540,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: warnColor.withValues(alpha: isDark ? 0.14 : 0.10),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: warnColor.withValues(alpha: 0.4), width: 0.8),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded, size: 17, color: warnColor),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isThai
                        ? 'คุณสามารถปรับเปลี่ยนกฎภาษีและเพดานลดหย่อนได้ตามประกาศล่าสุดของกรมสรรพากร โดยไม่ต้องแก้โค้ดโปรแกรม'
                        : 'Customize tax rules and deduction ceilings to match the latest Revenue Department announcements.',
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 12,
                      color: primaryText,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _buildHeader(isThai ? 'ค่าลดหย่อนส่วนบุคคลและครอบครัว (บาท)' : 'Personal & Family Allowances (THB)', secondaryText),
          _buildNumberField(context, isThai ? 'ลดหย่อนส่วนตัว' : 'Personal Allowance', _personalCtrl, primaryText: primaryText),
          _buildNumberField(context, isThai ? 'ลดหย่อนคู่สมรส (ไม่มีเงินได้)' : 'Spouse Allowance', _spouseCtrl, primaryText: primaryText),
          _buildNumberField(context, isThai ? 'ลดหย่อนบุตร (ต่อคน)' : 'Child Allowance (per child)', _childCtrl, primaryText: primaryText),
          const SizedBox(height: 8),
          _buildHeader(isThai ? 'การหักค่าใช้จ่ายตามมาตรา 40' : 'Section 40 Expense Deductions', secondaryText),
          Row(
            children: [
              Expanded(child: _buildNumberField(context, isThai ? 'อัตรา 40(1)+(2)' : 'Rate 40(1)+(2)', _expenseRateCtrl, isPercent: true, primaryText: primaryText)),
              const SizedBox(width: 8),
              Expanded(child: _buildNumberField(context, isThai ? 'เพดาน 40(1)+(2)' : 'Cap 40(1)+(2)', _expenseMaxCtrl, primaryText: primaryText)),
            ],
          ),
          Row(
            children: [
              Expanded(child: _buildNumberField(context, isThai ? '40(6) แพทย์เวชกรรม' : '40(6) Medical', _medical406Ctrl, isPercent: true, primaryText: primaryText)),
              const SizedBox(width: 8),
              Expanded(child: _buildNumberField(context, isThai ? '40(8) เหมาทั่วไป' : '40(8) General', _flat408Ctrl, isPercent: true, primaryText: primaryText)),
            ],
          ),
          const SizedBox(height: 8),
          _buildHeader(isThai ? 'เพดานค่าลดหย่อนกองทุนและประกัน (บาท)' : 'Insurance & Fund Ceilings (THB)', secondaryText),
          _buildNumberField(context, isThai ? 'ประกันสังคม (สูงสุด/ปี)' : 'Social Security (Max/Year)', _socialSecurityCtrl, primaryText: primaryText),
          _buildNumberField(context, isThai ? 'ประกันชีวิตทั่วไป (สูงสุด/ปี)' : 'Life Insurance (Max/Year)', _lifeInsuranceCtrl, primaryText: primaryText),
          _buildNumberField(context, isThai ? 'ประกันสุขภาพตนเอง (สูงสุด/ปี)' : 'Health Insurance (Max/Year)', _healthInsuranceCtrl, primaryText: primaryText),
          _buildNumberField(context, isThai ? 'กองทุน ThaiESG (สูงสุด/ปี)' : 'ThaiESG Fund (Max/Year)', _thaiEsgCtrl, primaryText: primaryText),
        ],
      ),
      footer: AdaptiveFormFooter(
        cancelLabel: isThai ? 'ยกเลิก' : 'Cancel',
        submitLabel: isThai ? 'บันทึกกฎภาษี' : 'Save Rules',
        isSaving: _isSaving,
        onCancel: () => Navigator.of(context).pop(),
        onSubmit: _save,
      ),
    );
  }

  Widget _buildHeader(String title, Color secondaryText) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, top: 2),
      child: Text(
        title,
        style: TextStyle(
          fontFamily: VaultTheme.fontFamily,
          fontWeight: FontWeight.w700,
          fontSize: 12.5,
          color: secondaryText,
        ),
      ),
    );
  }

  Widget _buildNumberField(
    BuildContext context,
    String label,
    TextEditingController ctrl, {
    bool isPercent = false,
    required Color primaryText,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: ctrl,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*'))],
        style: VaultTheme.tabular(fontSize: 14, fontWeight: FontWeight.w600, color: primaryText),
        decoration: AdaptiveFormModalShell.inputDecoration(
          context,
          labelText: label,
          suffixText: isPercent ? '%' : 'บาท',
        ),
      ),
    );
  }
}
