import 'package:drift/drift.dart' as drift;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/vault_theme.dart';
import '../../../core/widgets/app_dropdown.dart';

class _InsuranceTypeOption {
  final String value;
  final String labelTh;
  final String labelEn;
  final IconData icon;
  final Color color;

  const _InsuranceTypeOption({
    required this.value,
    required this.labelTh,
    required this.labelEn,
    required this.icon,
    required this.color,
  });
}

class InsurancePolicyFormDialog extends ConsumerStatefulWidget {
  final InsurancePolicy? existingPolicy;
  final bool isBottomSheet;

  const InsurancePolicyFormDialog({
    super.key,
    this.existingPolicy,
    this.isBottomSheet = false,
  });

  static Future<bool?> show(BuildContext context, {InsurancePolicy? existingPolicy}) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    if (screenWidth < 600) {
      return showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        builder: (_) => InsurancePolicyFormDialog(
          existingPolicy: existingPolicy,
          isBottomSheet: true,
        ),
      );
    }
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => InsurancePolicyFormDialog(
        existingPolicy: existingPolicy,
        isBottomSheet: false,
      ),
    );
  }

  @override
  ConsumerState<InsurancePolicyFormDialog> createState() => _InsurancePolicyFormDialogState();
}

class _InsurancePolicyFormDialogState extends ConsumerState<InsurancePolicyFormDialog> {
  final _formKey = GlobalKey<FormState>();
  final _uuid = const Uuid();

  late TextEditingController _nameController;
  late TextEditingController _annualPremiumController;
  late TextEditingController _sumInsuredController;
  late TextEditingController _medicalCoverageController;
  late TextEditingController _totalPeriodsController;
  late TextEditingController _dueDayController;
  late TextEditingController _noteController;

  late String _insuranceType;
  int? _selectedDueMonth;
  bool _isSaving = false;

  static const List<_InsuranceTypeOption> _typeOptions = [
    _InsuranceTypeOption(
      value: 'savings',
      labelTh: 'ออมทรัพย์',
      labelEn: 'Savings',
      icon: Icons.savings_outlined,
      color: Color(0xFF10AC84),
    ),
    _InsuranceTypeOption(
      value: 'life',
      labelTh: 'ประกันชีวิต',
      labelEn: 'Life',
      icon: Icons.favorite_outline_rounded,
      color: Color(0xFF3B82F6),
    ),
    _InsuranceTypeOption(
      value: 'health',
      labelTh: 'สุขภาพ',
      labelEn: 'Health',
      icon: Icons.local_hospital_outlined,
      color: Color(0xFF0D9488),
    ),
    _InsuranceTypeOption(
      value: 'critical_illness',
      labelTh: 'โรคร้ายแรง',
      labelEn: 'Critical Illness',
      icon: Icons.health_and_safety_outlined,
      color: Color(0xFF8B5CF6),
    ),
    _InsuranceTypeOption(
      value: 'accident',
      labelTh: 'อุบัติเหตุ',
      labelEn: 'Accident',
      icon: Icons.shield_outlined,
      color: Color(0xFFF97316),
    ),
  ];

  static const List<String> _monthNamesTh = [
    'มกราคม', 'กุมภาพันธ์', 'มีนาคม', 'เมษายน', 'พฤษภาคม', 'มิถุนายน',
    'กรกฎาคม', 'สิงหาคม', 'กันยายน', 'ตุลาคม', 'พฤศจิกายน', 'ธันวาคม',
  ];

  static const List<String> _monthNamesEn = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December',
  ];

  String _formatSatangForInput(int satang, {bool emptyWhenZero = false}) {
    if (emptyWhenZero && satang <= 0) return '';
    if (satang % 100 == 0) {
      return (satang ~/ 100).toString();
    }
    return Money(satang).toDecimal.toString();
  }

  String _normalizeInsuranceType(String? raw) {
    if (raw == null || raw.isEmpty || raw == 'endowment') return 'savings';
    final known = _typeOptions.any((t) => t.value == raw);
    return known ? raw : 'savings';
  }

  @override
  void initState() {
    super.initState();
    final p = widget.existingPolicy;
    _nameController = TextEditingController(text: p?.policyName ?? '');
    _insuranceType = _normalizeInsuranceType(p?.insuranceType);
    _annualPremiumController = TextEditingController(
      text: p != null ? _formatSatangForInput(p.annualPremiumSatang) : '',
    );
    _sumInsuredController = TextEditingController(
      text: p != null ? _formatSatangForInput(p.sumInsuredSatang) : '',
    );
    _medicalCoverageController = TextEditingController(
      text: p != null ? _formatSatangForInput(p.medicalCoverageSatang, emptyWhenZero: true) : '',
    );
    _totalPeriodsController = TextEditingController(
      text: p != null ? p.totalPeriods.toString() : '15',
    );
    _dueDayController = TextEditingController(
      text: p?.paymentDueDay?.toString() ?? '5',
    );
    _selectedDueMonth = p?.paymentDueMonth ?? 10;
    _noteController = TextEditingController(text: p?.note ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _annualPremiumController.dispose();
    _sumInsuredController.dispose();
    _medicalCoverageController.dispose();
    _totalPeriodsController.dispose();
    _dueDayController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  int _parseInputToSatang(String raw) {
    final cleaned = raw.replaceAll(',', '').trim();
    if (cleaned.isEmpty) return 0;
    return Money.tryParse(cleaned)?.inSatang ?? 0;
  }

  Future<void> _save() async {
    if (_isSaving) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);
    try {
      final dao = ref.read(insuranceDaoProvider);
      final now = DateTime.now();

      final premiumSatang = _parseInputToSatang(_annualPremiumController.text);
      final sumInsuredSatang = _parseInputToSatang(_sumInsuredController.text);
      final medicalSatang = _parseInputToSatang(_medicalCoverageController.text);
      final totalPeriods = int.tryParse(_totalPeriodsController.text.trim()) ?? 1;
      final dueDayText = _dueDayController.text.trim();
      final dueDay = dueDayText.isEmpty ? null : int.tryParse(dueDayText);
      final noteText = _noteController.text.trim();

      if (widget.existingPolicy == null) {
        final newId = _uuid.v4();
        await dao.createPolicy(
          InsurancePoliciesCompanion.insert(
            id: newId,
            policyName: _nameController.text.trim(),
            insuranceType: _insuranceType,
            sumInsuredSatang: sumInsuredSatang,
            medicalCoverageSatang: medicalSatang,
            annualPremiumSatang: premiumSatang,
            totalPeriods: drift.Value(totalPeriods),
            paymentDueDay: drift.Value(dueDay),
            paymentDueMonth: drift.Value(_selectedDueMonth),
            note: drift.Value(noteText.isEmpty ? null : noteText),
            createdAt: now,
            updatedAt: now,
          ),
        );
      } else {
        await dao.updatePolicy(
          InsurancePoliciesCompanion(
            id: drift.Value(widget.existingPolicy!.id),
            policyName: drift.Value(_nameController.text.trim()),
            insuranceType: drift.Value(_insuranceType),
            sumInsuredSatang: drift.Value(sumInsuredSatang),
            medicalCoverageSatang: drift.Value(medicalSatang),
            annualPremiumSatang: drift.Value(premiumSatang),
            totalPeriods: drift.Value(totalPeriods),
            paymentDueDay: drift.Value(dueDay),
            paymentDueMonth: drift.Value(_selectedDueMonth),
            note: drift.Value(noteText.isEmpty ? null : noteText),
            updatedAt: drift.Value(now),
          ),
        );
      }

      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _delete() async {
    if (_isSaving) return;
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: VaultTheme.surface(ctx),
        title: Text(
          isThai ? 'ลบกรมธรรม์' : 'Delete Policy',
          style: TextStyle(color: VaultTheme.primaryText(ctx)),
        ),
        content: Text(
          isThai
              ? 'คุณต้องการลบกรมธรรม์ "${widget.existingPolicy!.policyName}" ใช่หรือไม่? (ประวัติการชำระเงินเดิมจะไม่ถูกลบ)'
              : 'Are you sure you want to delete "${widget.existingPolicy!.policyName}"? (Existing payment transactions will be kept.)',
          style: TextStyle(color: VaultTheme.secondaryText(ctx)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(isThai ? 'ยกเลิก' : 'Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: VaultTheme.negative(ctx)),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(isThai ? 'ยืนยันลบ' : 'Delete'),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      setState(() => _isSaving = true);
      try {
        await ref.read(insuranceDaoProvider).deletePolicy(widget.existingPolicy!.id);
        if (mounted) Navigator.of(context).pop(true);
      } finally {
        if (mounted) setState(() => _isSaving = false);
      }
    }
  }

  InputDecoration _fieldDecoration(
    BuildContext context, {
    required String labelText,
    String? hintText,
    String? suffixText,
    EdgeInsetsGeometry? contentPadding,
  }) {
    final borderColor = VaultTheme.border(context);
    final accentColor = VaultTheme.accent(context);
    return InputDecoration(
      labelText: labelText,
      hintText: hintText,
      suffixText: suffixText,
      filled: true,
      fillColor: VaultTheme.background(context),
      labelStyle: TextStyle(
        fontFamily: VaultTheme.fontFamily,
        fontSize: 13.5,
        color: VaultTheme.secondaryText(context),
      ),
      hintStyle: TextStyle(
        fontFamily: VaultTheme.fontFamily,
        fontSize: 13,
        color: VaultTheme.mutedText(context),
      ),
      suffixStyle: TextStyle(
        fontFamily: VaultTheme.fontFamily,
        fontSize: 13,
        color: VaultTheme.secondaryText(context),
      ),
      contentPadding: contentPadding ?? const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: borderColor),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: borderColor),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: accentColor, width: 1.6),
      ),
    );
  }

  Widget _buildSectionHeader(BuildContext context, IconData icon, String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Icon(icon, size: 17, color: VaultTheme.accent(context)),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: VaultTheme.fontFamily,
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: VaultTheme.primaryText(context),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTypeChipSelector(BuildContext context, bool isThai) {
    final isDark = VaultTheme.isDark(context);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: _typeOptions.map((opt) {
        final isSelected = _insuranceType == opt.value;
        final Color fgColor = isSelected
            ? (isDark ? opt.color.withValues(alpha: 0.95) : opt.color)
            : VaultTheme.primaryText(context);
        final Color bgColor = isSelected
            ? opt.color.withValues(alpha: isDark ? 0.22 : 0.12)
            : VaultTheme.background(context);
        final Color borderColor = isSelected
            ? opt.color.withValues(alpha: isDark ? 0.75 : 0.65)
            : VaultTheme.border(context);

        return Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => setState(() => _insuranceType = opt.value),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              constraints: const BoxConstraints(minHeight: 42),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: borderColor, width: isSelected ? 1.5 : 1),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    opt.icon,
                    size: 16,
                    color: isSelected ? fgColor : VaultTheme.secondaryText(context),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    isThai ? opt.labelTh : opt.labelEn,
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 12.5,
                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                      color: isSelected
                          ? (isDark ? Colors.white : VaultTheme.primaryText(context))
                          : VaultTheme.secondaryText(context),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildDueReminderPreview(BuildContext context, bool isThai) {
    final isDark = VaultTheme.isDark(context);
    final accent = VaultTheme.accent(context);
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: _dueDayController,
      builder: (context, dayValue, _) {
        final day = int.tryParse(dayValue.text.trim());
        final month = _selectedDueMonth;
        final hasValidSchedule = day != null && day >= 1 && day <= 31 && month != null && month >= 1 && month <= 12;
        final monthName = hasValidSchedule
            ? (isThai ? _monthNamesTh[month - 1] : _monthNamesEn[month - 1])
            : '';

        final text = hasValidSchedule
            ? (isThai
                ? 'แจ้งเตือนล่วงหน้า 30 วันก่อนวันที่ $day $monthName ของทุกปี'
                : 'Reminder appears 30 days before $monthName $day every year')
            : (isThai
                ? 'ระบุวันที่ (1–31) และเดือนที่ชำระ เพื่อเปิดใช้การแจ้งเตือนล่วงหน้า'
                : 'Enter a valid due day (1–31) and month to enable due alerts');

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: isDark ? 0.14 : 0.08),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: accent.withValues(alpha: isDark ? 0.35 : 0.22)),
          ),
          child: Row(
            children: [
              Icon(
                hasValidSchedule ? Icons.notifications_active_outlined : Icons.info_outline_rounded,
                size: 16,
                color: accent,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  text,
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 12,
                    height: 1.35,
                    color: VaultTheme.primaryText(context),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBodyContent(BuildContext context, bool isEdit, bool isThai) {
    final surface = VaultTheme.surface(context);
    final accent = VaultTheme.accent(context);
    final isDark = VaultTheme.isDark(context);
    final saveButtonFg = ThemeData.estimateBrightnessForColor(accent) == Brightness.dark
        ? Colors.white
        : Colors.black87;

    final monthItems = List.generate(12, (index) {
      return DropdownMenuItem<int>(
        value: index + 1,
        child: Text(
          isThai ? _monthNamesTh[index] : _monthNamesEn[index],
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 13.5,
            color: VaultTheme.primaryText(context),
          ),
        ),
      );
    });

    final annualPremiumField = TextFormField(
      controller: _annualPremiumController,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.,]'))],
      style: TextStyle(color: VaultTheme.primaryText(context)),
      decoration: _fieldDecoration(
        context,
        labelText: isThai ? 'เบี้ยประกันต่อปี (บาท) *' : 'Annual Premium (THB) *',
        hintText: '45000',
        suffixText: '฿',
      ),
      validator: (v) {
        if (v == null || v.trim().isEmpty) {
          return isThai ? 'กรุณาระบุเบี้ย' : 'Required';
        }
        if (Money.tryParse(v) == null) {
          return isThai ? 'ตัวเลขไม่ถูกต้อง' : 'Invalid number';
        }
        return null;
      },
    );

    final sumInsuredField = TextFormField(
      controller: _sumInsuredController,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.,]'))],
      style: TextStyle(color: VaultTheme.primaryText(context)),
      decoration: _fieldDecoration(
        context,
        labelText: isThai ? 'ทุนประกัน / คุ้มครอง (บาท)' : 'Sum Insured (THB)',
        hintText: '100000',
        suffixText: '฿',
      ),
      validator: (v) {
        if (v == null || v.trim().isEmpty) return null;
        if (Money.tryParse(v) == null) {
          return isThai ? 'ตัวเลขไม่ถูกต้อง' : 'Invalid number';
        }
        return null;
      },
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.isBottomSheet) ...[
          const SizedBox(height: 10),
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: VaultTheme.border(context),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ],

        // Header
        Padding(
          padding: EdgeInsets.fromLTRB(20, widget.isBottomSheet ? 10 : 18, 12, 12),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isDark ? 0.18 : 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  isEdit ? Icons.edit_note_rounded : Icons.add_moderator_rounded,
                  color: accent,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isEdit
                          ? (isThai ? 'แก้ไขกรมธรรม์ประกันภัย' : 'Edit Insurance Policy')
                          : (isThai ? 'เพิ่มกรมธรรม์ประกันภัย' : 'Add Insurance Policy'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: VaultTheme.primaryText(context),
                      ),
                    ),
                    if (isEdit && widget.existingPolicy != null)
                      Text(
                        widget.existingPolicy!.policyName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: VaultTheme.fontFamily,
                          fontSize: 12,
                          color: VaultTheme.secondaryText(context),
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                icon: Icon(Icons.close_rounded, color: VaultTheme.secondaryText(context)),
                tooltip: isThai ? 'ปิด' : 'Close',
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
        Divider(height: 1, color: VaultTheme.border(context)),

        // Scrollable Form Body
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Section 1: Policy Details
                  _buildSectionHeader(
                    context,
                    Icons.description_outlined,
                    isThai ? 'ข้อมูลกรมธรรม์' : 'Policy Details',
                  ),
                  TextFormField(
                    controller: _nameController,
                    style: TextStyle(color: VaultTheme.primaryText(context)),
                    decoration: _fieldDecoration(
                      context,
                      labelText: isThai ? 'ชื่อกรมธรรม์ *' : 'Policy Name *',
                      hintText: isThai
                          ? 'เช่น เมืองไทยประกันชีวิต ออมมั่งคั่ง 15/20'
                          : 'e.g. AIA Health Happy',
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? (isThai ? 'กรุณากรอกชื่อกรมธรรม์' : 'Please enter policy name')
                        : null,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    isThai ? 'ประเภทประกันภัย *' : 'Insurance Type *',
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: VaultTheme.secondaryText(context),
                    ),
                  ),
                  const SizedBox(height: 8),
                  _buildTypeChipSelector(context, isThai),

                  const SizedBox(height: 20),

                  // Section 2: Premium & Coverage
                  _buildSectionHeader(
                    context,
                    Icons.shield_outlined,
                    isThai ? 'เบี้ยประกันและวงเงินคุ้มครอง' : 'Premium & Coverage',
                  ),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      if (constraints.maxWidth >= 440) {
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: annualPremiumField),
                            const SizedBox(width: 12),
                            Expanded(child: sumInsuredField),
                          ],
                        );
                      }
                      return Column(
                        children: [
                          annualPremiumField,
                          const SizedBox(height: 12),
                          sumInsuredField,
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _medicalCoverageController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.,]'))],
                    style: TextStyle(color: VaultTheme.primaryText(context)),
                    decoration: _fieldDecoration(
                      context,
                      labelText: isThai ? 'วงเงินค่ารักษาพยาบาล (บาท)' : 'Medical Coverage Limit (THB)',
                      hintText: isThai ? 'เช่น 5000000 (เว้นว่างได้ถ้าไม่มี)' : 'Optional, e.g. 5000000',
                      suffixText: '฿',
                    ),
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) return null;
                      if (Money.tryParse(v) == null) {
                        return isThai ? 'ตัวเลขไม่ถูกต้อง' : 'Invalid number';
                      }
                      return null;
                    },
                  ),

                  const SizedBox(height: 20),

                  // Section 3: Payment Schedule & Reminder
                  _buildSectionHeader(
                    context,
                    Icons.calendar_month_outlined,
                    isThai ? 'รอบการชำระและการแจ้งเตือน' : 'Payment Schedule & Reminder',
                  ),
                  TextFormField(
                    controller: _totalPeriodsController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    style: TextStyle(color: VaultTheme.primaryText(context)),
                    decoration: _fieldDecoration(
                      context,
                      labelText: isThai ? 'จำนวนงวดทั้งหมด' : 'Total Payment Periods',
                      hintText: '15',
                      suffixText: isThai ? 'งวด' : 'periods',
                    ),
                    validator: (v) {
                      final parsed = int.tryParse((v ?? '').trim());
                      if (parsed == null || parsed < 1) {
                        return isThai ? 'ระบุอย่างน้อย 1 งวด' : 'At least 1';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextFormField(
                          controller: _dueDayController,
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          style: TextStyle(color: VaultTheme.primaryText(context)),
                          decoration: _fieldDecoration(
                            context,
                            labelText: isThai ? 'วันที่ชำระ (1–31)' : 'Due Day (1–31)',
                            hintText: '5',
                          ),
                          validator: (v) {
                            final text = (v ?? '').trim();
                            if (text.isEmpty) return null;
                            final d = int.tryParse(text);
                            if (d == null || d < 1 || d > 31) {
                              return isThai ? 'ระบุ 1–31' : '1–31';
                            }
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 3,
                        child: AppDropdownFormField<int>(
                          initialValue: _selectedDueMonth,
                          isExpanded: true,
                          dropdownColor: surface,
                          style: TextStyle(
                            fontFamily: VaultTheme.fontFamily,
                            fontSize: 13.5,
                            color: VaultTheme.primaryText(context),
                          ),
                          decoration: _fieldDecoration(
                            context,
                            labelText: isThai ? 'เดือนที่ชำระ' : 'Due Month',
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
                          ),
                          items: monthItems,
                          onChanged: (v) => setState(() => _selectedDueMonth = v),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _buildDueReminderPreview(context, isThai),

                  const SizedBox(height: 20),

                  // Section 4: Notes
                  _buildSectionHeader(
                    context,
                    Icons.sticky_note_2_outlined,
                    isThai ? 'หมายเหตุเพิ่มเติม' : 'Additional Notes',
                  ),
                  TextFormField(
                    controller: _noteController,
                    maxLines: 2,
                    style: TextStyle(color: VaultTheme.primaryText(context)),
                    decoration: _fieldDecoration(
                      context,
                      labelText: isThai ? 'หมายเหตุเพิ่มเติม (ถ้ามี)' : 'Notes (optional)',
                      hintText: isThai
                          ? 'เช่น เลขที่กรมธรรม์, ช่องทางชำระเงิน, ตัวแทนดูแล'
                          : 'e.g. Policy number, payment channel, agent',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        // Bottom Action Bar
        Divider(height: 1, color: VaultTheme.border(context)),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                if (isEdit)
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: VaultTheme.negative(context),
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: Text(isThai ? 'ลบ' : 'Delete'),
                    onPressed: _isSaving ? null : _delete,
                  ),
                const Spacer(),
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: VaultTheme.secondaryText(context),
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
                  child: Text(isThai ? 'ยกเลิก' : 'Cancel'),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: accent,
                      foregroundColor: saveButtonFg,
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: _isSaving
                        ? SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: saveButtonFg),
                          )
                        : const Icon(Icons.check_rounded, size: 18),
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        isEdit
                            ? (isThai ? 'บันทึกการแก้ไข' : 'Save Changes')
                            : (isThai ? 'เพิ่มกรมธรรม์' : 'Add Policy'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    onPressed: _isSaving ? null : _save,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existingPolicy != null;
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final surface = VaultTheme.surface(context);

    if (widget.isBottomSheet) {
      final viewInsets = MediaQuery.viewInsetsOf(context).bottom;
      final maxHeight = MediaQuery.sizeOf(context).height * 0.92;
      return Padding(
        padding: EdgeInsets.only(bottom: viewInsets),
        child: Container(
          constraints: BoxConstraints(maxHeight: maxHeight),
          decoration: BoxDecoration(
            color: surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: _buildBodyContent(context, isEdit, isThai),
        ),
      );
    }

    return Dialog(
      backgroundColor: surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 560,
          maxHeight: MediaQuery.sizeOf(context).height * 0.88,
        ),
        child: _buildBodyContent(context, isEdit, isThai),
      ),
    );
  }
}
