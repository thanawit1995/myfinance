import 'package:drift/drift.dart' as drift;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/vault_theme.dart';
import '../../../../core/widgets/adaptive_form_modal.dart';
import '../../../core/widgets/app_dropdown.dart';

String _formatSatangForInput(int satang) {
  final sign = satang < 0 ? '-' : '';
  final abs = satang.abs();
  return '$sign${abs ~/ 100}.${(abs % 100).toString().padLeft(2, '0')}';
}

class InsuranceFormDialog extends ConsumerStatefulWidget {
  final InsurancePolicy? policyToEdit;
  final bool isBottomSheet;

  const InsuranceFormDialog({
    super.key,
    this.policyToEdit,
    this.isBottomSheet = false,
  });

  static Future<bool?> show(BuildContext context, {InsurancePolicy? policy}) {
    return showAdaptiveFormModal<bool>(
      context: context,
      builder: (_, isBottomSheet) => InsuranceFormDialog(
        policyToEdit: policy,
        isBottomSheet: isBottomSheet,
      ),
    );
  }

  @override
  ConsumerState<InsuranceFormDialog> createState() => _InsuranceFormDialogState();
}

class _InsuranceFormDialogState extends ConsumerState<InsuranceFormDialog> {
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _nameController;
  late TextEditingController _sumInsuredController;
  late TextEditingController _medicalCoverageController;
  late TextEditingController _annualPremiumController;
  late TextEditingController _noteController;

  String _insuranceType = 'life';
  DateTime? _dueDate;
  bool _isSaving = false;

  Map<String, String> _getTypeLabels(bool isThai) => {
        'life': isThai ? 'ประกันชีวิต (Life)' : 'Life Insurance',
        'health': isThai ? 'ประกันสุขภาพ (Health)' : 'Health Insurance',
        'accident': isThai ? 'ประกันอุบัติเหตุ (Accident)' : 'Accident Insurance',
        'critical_illness': isThai ? 'ประกันโรคร้ายแรง (CI)' : 'Critical Illness (CI)',
        'savings': isThai ? 'ประกันออมทรัพย์ (Endowment)' : 'Savings / Endowment',
        'other': isThai ? 'อื่นๆ' : 'Other',
      };

  @override
  void initState() {
    super.initState();
    final item = widget.policyToEdit;
    _nameController = TextEditingController(text: item?.policyName ?? '');
    _sumInsuredController = TextEditingController(
      text: item != null ? _formatSatangForInput(item.sumInsuredSatang) : '',
    );
    _medicalCoverageController = TextEditingController(
      text: item != null ? _formatSatangForInput(item.medicalCoverageSatang) : '',
    );
    _annualPremiumController = TextEditingController(
      text: item != null ? _formatSatangForInput(item.annualPremiumSatang) : '',
    );
    _noteController = TextEditingController(text: item?.note ?? '');

    _insuranceType = item?.insuranceType ?? 'life';
    _dueDate = item?.dueDate;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _sumInsuredController.dispose();
    _medicalCoverageController.dispose();
    _annualPremiumController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _pickDueDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2050),
    );
    if (picked != null) {
      setState(() => _dueDate = picked);
    }
  }

  Future<void> _save() async {
    if (_isSaving || !_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);

    try {
      final dao = ref.read(insuranceDaoProvider);
      final sumInsuredSatang =
          (Money.tryParse(_sumInsuredController.text) ?? const Money.zero()).inSatang;
      final medCoverageSatang =
          (Money.tryParse(_medicalCoverageController.text) ?? const Money.zero()).inSatang;
      final annualPremiumSatang =
          (Money.tryParse(_annualPremiumController.text) ?? const Money.zero()).inSatang;

      if (widget.policyToEdit == null) {
        await dao.createPolicy(
          InsurancePoliciesCompanion.insert(
            id: const Uuid().v4(),
            policyName: _nameController.text.trim(),
            insuranceType: _insuranceType,
            sumInsuredSatang: sumInsuredSatang,
            medicalCoverageSatang: medCoverageSatang,
            annualPremiumSatang: annualPremiumSatang,
            dueDate: drift.Value(_dueDate),
            note: drift.Value(
              _noteController.text.trim().isEmpty ? null : _noteController.text.trim(),
            ),
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
          ),
        );
      } else {
        await dao.updatePolicy(
          InsurancePoliciesCompanion(
            id: drift.Value(widget.policyToEdit!.id),
            policyName: drift.Value(_nameController.text.trim()),
            insuranceType: drift.Value(_insuranceType),
            sumInsuredSatang: drift.Value(sumInsuredSatang),
            medicalCoverageSatang: drift.Value(medCoverageSatang),
            annualPremiumSatang: drift.Value(annualPremiumSatang),
            dueDate: drift.Value(_dueDate),
            note: drift.Value(
              _noteController.text.trim().isEmpty ? null : _noteController.text.trim(),
            ),
            updatedAt: drift.Value(DateTime.now()),
          ),
        );
      }

      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final isEditing = widget.policyToEdit != null;
    final typeLabels = _getTypeLabels(isThai);

    return AdaptiveFormModalShell(
      isBottomSheet: widget.isBottomSheet,
      title: isEditing
          ? (isThai ? 'แก้ไขกรมธรรม์ประกัน' : 'Edit Insurance Policy')
          : (isThai ? 'เพิ่มกรมธรรม์ประกันใหม่' : 'Add New Insurance Policy'),
      subtitle: isThai
          ? 'บันทึกความคุ้มครองและเบี้ยประกันรายปี'
          : 'Track coverage and annual premium',
      leadingIcon: Icons.shield_outlined,
      body: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _nameController,
              decoration: AdaptiveFormModalShell.inputDecoration(
                context,
                labelText:
                    isThai ? 'ชื่อแผนประกัน / กรมธรรม์ / บริษัท *' : 'Policy Name / Insurer *',
                hintText: isThai
                    ? 'เช่น AIA สุขภาพเหมาจ่าย, เมืองไทยประกันชีวิต 10/1'
                    : 'e.g. AIA Health, Muang Thai Life',
              ),
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? (isThai ? 'กรุณาระบุชื่อ' : 'Please specify policy name')
                  : null,
            ),
            const SizedBox(height: 12),
            AppDropdownFormField<String>(
              initialValue: _insuranceType,
              isExpanded: true,
              dropdownColor: VaultTheme.surface(context),
              decoration: AdaptiveFormModalShell.inputDecoration(
                context,
                labelText: isThai ? 'ประเภทประกัน' : 'Insurance Type',
              ),
              items: typeLabels.entries
                  .map((e) => DropdownMenuItem(
                        value: e.key,
                        child: Text(e.value, overflow: TextOverflow.ellipsis),
                      ))
                  .toList(),
              onChanged: (val) {
                if (val != null) setState(() => _insuranceType = val);
              },
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _sumInsuredController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                    ],
                    style: VaultTheme.tabular(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: VaultTheme.primaryText(context),
                    ),
                    decoration: AdaptiveFormModalShell.inputDecoration(
                      context,
                      labelText: isThai ? 'ทุนประกันชีวิต' : 'Life Sum Insured',
                      hintText: '0.00',
                      suffixText: isThai ? 'บาท' : 'THB',
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _medicalCoverageController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                    ],
                    style: VaultTheme.tabular(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: VaultTheme.primaryText(context),
                    ),
                    decoration: AdaptiveFormModalShell.inputDecoration(
                      context,
                      labelText: isThai ? 'วงเงินสุขภาพ/CI' : 'Medical / CI',
                      hintText: '0.00',
                      suffixText: isThai ? 'บาท' : 'THB',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _annualPremiumController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                    ],
                    style: VaultTheme.tabular(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: VaultTheme.primaryText(context),
                    ),
                    decoration: AdaptiveFormModalShell.inputDecoration(
                      context,
                      labelText: isThai ? 'เบี้ยต่อปี (บาท) *' : 'Annual Premium *',
                      hintText: '0.00',
                      suffixText: isThai ? 'บาท' : 'THB',
                    ),
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) {
                        return isThai ? 'กรุณาระบุ' : 'Required';
                      }
                      if (Money.tryParse(v.trim()) == null) {
                        return isThai ? 'ตัวเลขไม่ถูกต้อง' : 'Invalid number';
                      }
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: _pickDueDate,
                    child: Container(
                      height: 46,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: VaultTheme.surfaceSubtle(context).withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: VaultTheme.border(context).withValues(alpha: 0.75),
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.calendar_today,
                            size: 16,
                            color: VaultTheme.accent(context),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _dueDate != null
                                  ? DateFormat('dd/MM/yyyy').format(_dueDate!)
                                  : (isThai ? 'วันครบกำหนด' : 'Due Date'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: _dueDate != null
                                    ? VaultTheme.primaryText(context)
                                    : VaultTheme.secondaryText(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _noteController,
              decoration: AdaptiveFormModalShell.inputDecoration(
                context,
                labelText: isThai
                    ? 'บันทึกเพิ่มเติม (เลขกรมธรรม์, ผู้รับผลประโยชน์)'
                    : 'Notes (e.g. policy no., beneficiary)',
              ),
            ),
          ],
        ),
      ),
      footer: AdaptiveFormFooter(
        cancelLabel: isThai ? 'ยกเลิก' : 'Cancel',
        submitLabel: isEditing
            ? (isThai ? 'บันทึกการแก้ไข' : 'Save')
            : (isThai ? 'เพิ่มกรมธรรม์' : 'Add Policy'),
        isSaving: _isSaving,
        onCancel: () => Navigator.of(context).pop(false),
        onSubmit: _save,
      ),
    );
  }
}
