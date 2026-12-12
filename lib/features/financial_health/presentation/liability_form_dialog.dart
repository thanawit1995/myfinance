import 'dart:math' as math;
import 'package:drift/drift.dart' as drift;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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

class LiabilityFormDialog extends ConsumerStatefulWidget {
  final Liability? liabilityToEdit;
  final bool isBottomSheet;

  const LiabilityFormDialog({
    super.key,
    this.liabilityToEdit,
    this.isBottomSheet = false,
  });

  static Future<bool?> show(BuildContext context, {Liability? liability}) {
    return showAdaptiveFormModal<bool>(
      context: context,
      builder: (_, isBottomSheet) => LiabilityFormDialog(
        liabilityToEdit: liability,
        isBottomSheet: isBottomSheet,
      ),
    );
  }

  @override
  ConsumerState<LiabilityFormDialog> createState() => _LiabilityFormDialogState();
}

class _LiabilityFormDialogState extends ConsumerState<LiabilityFormDialog> {
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _nameController;
  late TextEditingController _principalController;
  late TextEditingController _monthlyPaymentController;
  late TextEditingController _interestRateController;
  late TextEditingController _noteController;

  String _liabilityType = 'personal_loan';
  bool _isShortTerm = false;
  String? _linkedAccountId;
  int _dueDay = 5;
  bool _autoPay = false;
  String? _autoPayAccountId;

  List<Account> _availableAccounts = [];
  bool _isLoading = true;
  bool _isSaving = false;

  Map<String, String> _getTypeLabels(bool isThai) => {
        'credit_card': isThai ? 'บัตรเครดิต' : 'Credit Card',
        'personal_loan': isThai ? 'สินเชื่อส่วนบุคคล' : 'Personal Loan',
        'mortgage': isThai ? 'สินเชื่อบ้าน/ที่อยู่อาศัย' : 'Mortgage / Housing Loan',
        'auto_loan': isThai ? 'สินเชื่อรถยนต์' : 'Auto / Car Loan',
        'other': isThai ? 'หนี้สินอื่นๆ' : 'Other Debt',
      };

  @override
  void initState() {
    super.initState();
    final item = widget.liabilityToEdit;
    _nameController = TextEditingController(text: item?.name ?? '');
    _principalController = TextEditingController(
      text: item != null ? _formatSatangForInput(item.remainingPrincipalSatang) : '',
    );
    _monthlyPaymentController = TextEditingController(
      text: item != null ? _formatSatangForInput(item.monthlyPaymentSatang) : '',
    );
    _interestRateController = TextEditingController(
      text: item?.interestRatePercent ?? '',
    );
    _noteController = TextEditingController(text: item?.note ?? '');

    _liabilityType = item?.liabilityType ?? 'personal_loan';
    _isShortTerm = item?.isShortTerm ?? false;
    _linkedAccountId = item?.linkedAccountId;

    _loadAccounts();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _principalController.dispose();
    _monthlyPaymentController.dispose();
    _interestRateController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _loadAccounts() async {
    final accs = await ref.read(accountsDaoProvider).getActiveAccounts();
    int loadedDueDay = 5;
    bool loadedAutoPay = false;
    String? loadedAutoPayAccountId;

    if (widget.liabilityToEdit != null) {
      final rules = await ref.read(recurringTransactionsDaoProvider).getAllRules();
      final existingRule = rules
          .where((r) =>
              r.note?.contains('liability:${widget.liabilityToEdit!.id}') == true &&
              r.isActive)
          .firstOrNull;
      if (existingRule != null) {
        loadedAutoPay = true;
        loadedDueDay = existingRule.dayOfMonth ?? 5;
        loadedAutoPayAccountId = existingRule.sourceAccountId;
      }
    }

    if (mounted) {
      setState(() {
        _availableAccounts = accs;
        _dueDay = loadedDueDay;
        _autoPay = loadedAutoPay;
        _autoPayAccountId =
            loadedAutoPayAccountId ?? _linkedAccountId ?? (accs.isNotEmpty ? accs.first.id : null);
        _isLoading = false;
      });
    }
  }

  Future<void> _save() async {
    if (_isSaving || !_formKey.currentState!.validate()) return;
    setState(() => _isSaving = true);

    try {
      final dao = ref.read(liabilitiesDaoProvider);
      final principalMoney = Money.tryParse(_principalController.text) ?? const Money.zero();
      final monthlyPaymentMoney =
          Money.tryParse(_monthlyPaymentController.text) ?? const Money.zero();
      final interestRateStr = _interestRateController.text.trim().isEmpty
          ? '0.0'
          : _interestRateController.text.trim();

      final principalSatang = principalMoney.inSatang;
      final monthlyPaymentSatang = monthlyPaymentMoney.inSatang;
      final liabilityId = widget.liabilityToEdit?.id ?? const Uuid().v4();

      if (widget.liabilityToEdit == null) {
        await dao.createLiability(
          LiabilitiesCompanion.insert(
            id: liabilityId,
            name: _nameController.text.trim(),
            liabilityType: _liabilityType,
            remainingPrincipalSatang: principalSatang,
            monthlyPaymentSatang: monthlyPaymentSatang,
            interestRatePercent: interestRateStr,
            isShortTerm: _isShortTerm,
            linkedAccountId: drift.Value(_linkedAccountId),
            note: drift.Value(
              _noteController.text.trim().isEmpty ? null : _noteController.text.trim(),
            ),
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
          ),
        );
      } else {
        await dao.updateLiability(
          LiabilitiesCompanion(
            id: drift.Value(liabilityId),
            name: drift.Value(_nameController.text.trim()),
            liabilityType: drift.Value(_liabilityType),
            remainingPrincipalSatang: drift.Value(principalSatang),
            monthlyPaymentSatang: drift.Value(monthlyPaymentSatang),
            interestRatePercent: drift.Value(interestRateStr),
            isShortTerm: drift.Value(_isShortTerm),
            linkedAccountId: drift.Value(_linkedAccountId),
            note: drift.Value(
              _noteController.text.trim().isEmpty ? null : _noteController.text.trim(),
            ),
            updatedAt: drift.Value(DateTime.now()),
          ),
        );
      }

      // Handle Auto-Pay recurring rule
      try {
        final recurringDao = ref.read(recurringTransactionsDaoProvider);
        final rules = await recurringDao.getAllRules();
        final existingRule =
            rules.where((r) => r.note?.contains('liability:$liabilityId') == true).firstOrNull;
        final payAccId = _autoPayAccountId ??
            _linkedAccountId ??
            (_availableAccounts.isNotEmpty ? _availableAccounts.first.id : null);

        if (_autoPay && payAccId != null && monthlyPaymentSatang > 0) {
          final now = DateTime.now();
          var nextRun = DateTime(now.year, now.month, math.min(_dueDay, 28));
          if (nextRun.isBefore(now)) {
            nextRun = DateTime(now.year, now.month + 1, math.min(_dueDay, 28));
          }

          if (existingRule != null) {
            await recurringDao.updateRule(
              RecurringRulesCompanion(
                id: drift.Value(existingRule.id),
                title: drift.Value('ชำระค่างวด: ${_nameController.text.trim()}'),
                sourceAccountId: drift.Value(payAccId),
                amountSatang: drift.Value(monthlyPaymentSatang),
                dayOfMonth: drift.Value(_dueDay),
                nextRunDate: drift.Value(nextRun),
                autoPost: const drift.Value(true),
                isActive: const drift.Value(true),
                note: drift.Value('ตัดค่างวดหนี้สินอัตโนมัติ liability:$liabilityId'),
                updatedAt: drift.Value(now),
              ),
            );
          } else {
            await recurringDao.createRule(
              RecurringRulesCompanion.insert(
                id: const Uuid().v4(),
                title: 'ชำระค่างวด: ${_nameController.text.trim()}',
                transactionType: 'expense',
                sourceAccountId: payAccId,
                amountSatang: monthlyPaymentSatang,
                currencyCode: 'THB',
                frequency: 'monthly',
                dayOfMonth: drift.Value(_dueDay),
                nextRunDate: nextRun,
                autoPost: const drift.Value(true),
                note: drift.Value('ตัดค่างวดหนี้สินอัตโนมัติ liability:$liabilityId'),
                createdAt: now,
                updatedAt: now,
              ),
            );
          }
        } else if (!_autoPay && existingRule != null) {
          await recurringDao.updateRule(
            RecurringRulesCompanion(
              id: drift.Value(existingRule.id),
              isActive: const drift.Value(false),
              updatedAt: drift.Value(DateTime.now()),
            ),
          );
        }
      } catch (_) {}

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
    final isEditing = widget.liabilityToEdit != null;
    final typeLabels = _getTypeLabels(isThai);
    final accent = VaultTheme.accent(context);

    return AdaptiveFormModalShell(
      isBottomSheet: widget.isBottomSheet,
      title: isEditing
          ? (isThai ? 'แก้ไขรายการหนี้สิน' : 'Edit Debt')
          : (isThai ? 'เพิ่มรายการหนี้สินใหม่' : 'Add New Debt'),
      subtitle: isThai
          ? 'คำนวณยอดหนี้และแผนการผ่อนชำระอัตโนมัติ'
          : 'Track debt balance and auto-pay schedule',
      leadingIcon: Icons.credit_card_off_rounded,
      body: _isLoading
          ? const SizedBox(
              height: 140,
              child: Center(child: CircularProgressIndicator()),
            )
          : Form(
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
                          isThai ? 'ชื่อหนี้สิน / สถาบันการเงิน *' : 'Debt Name / Institution *',
                      hintText: isThai
                          ? 'เช่น สินเชื่อบ้าน ธอส, บัตรเครดิต KBank'
                          : 'e.g. Home Loan, Credit Card',
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? (isThai ? 'กรุณาระบุชื่อ' : 'Please enter name')
                        : null,
                  ),
                  const SizedBox(height: 12),
                  AppDropdownFormField<String>(
                    initialValue: _liabilityType,
                    isExpanded: true,
                    dropdownColor: VaultTheme.surface(context),
                    decoration: AdaptiveFormModalShell.inputDecoration(
                      context,
                      labelText: isThai ? 'ประเภทหนี้สิน' : 'Debt Type',
                    ),
                    items: typeLabels.entries
                        .map((e) => DropdownMenuItem(
                              value: e.key,
                              child: Text(e.value, overflow: TextOverflow.ellipsis),
                            ))
                        .toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setState(() {
                          _liabilityType = val;
                          if (val == 'credit_card') {
                            _isShortTerm = true;
                          }
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  AppDropdownFormField<String?>(
                    initialValue: _linkedAccountId,
                    isExpanded: true,
                    dropdownColor: VaultTheme.surface(context),
                    decoration: AdaptiveFormModalShell.inputDecoration(
                      context,
                      labelText:
                          isThai ? 'เชื่อมโยงกับบัญชีในแอป (ทางเลือก)' : 'Link with App Account (Optional)',
                      hintText: isThai
                          ? 'เลือกเพื่อดึงยอดคงค้างอัตโนมัติ'
                          : 'Select to pull live balance automatically',
                    ),
                    items: [
                      DropdownMenuItem<String?>(
                        value: null,
                        child: Text(
                          isThai ? '-- ไม่เชื่อมโยง (กรอกยอดเอง) --' : '-- Not Linked (Manual) --',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      ..._availableAccounts.map(
                        (a) => DropdownMenuItem<String?>(
                          value: a.id,
                          child: Text(
                            '${a.name} (${a.accountType})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: (val) {
                      setState(() {
                        _linkedAccountId = val;
                      });
                    },
                  ),
                  if (_linkedAccountId != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: VaultTheme.surfaceSubtle(context),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: accent.withValues(alpha: 0.4),
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.info_outline, size: 18, color: accent),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              isThai
                                  ? 'ระบบจะดึงยอดหนี้คงค้างจริงจากบัญชีนี้อัตโนมัติ เพื่อป้องกันการนับหนี้ซ้อน'
                                  : 'The system pulls live debt balance from this account to avoid double counting.',
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontSize: 12,
                                color: VaultTheme.primaryText(context),
                                height: 1.3,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _principalController,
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
                      labelText: _linkedAccountId != null
                          ? (isThai ? 'เงินต้นเริ่มต้น (บาท)' : 'Initial Principal (THB)')
                          : (isThai ? 'ยอดหนี้คงเหลือ (บาท) *' : 'Remaining Principal (THB) *'),
                      hintText: '0.00',
                      suffixText: isThai ? 'บาท' : 'THB',
                    ),
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) {
                        return isThai ? 'กรุณาระบุจำนวนเงิน' : 'Please specify amount';
                      }
                      if (Money.tryParse(v.trim()) == null) {
                        return isThai ? 'ตัวเลขไม่ถูกต้อง' : 'Invalid number';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _monthlyPaymentController,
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
                            labelText:
                                isThai ? 'ค่างวดต่อเดือน (บาท) *' : 'Monthly Payment (THB) *',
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
                        child: TextFormField(
                          controller: _interestRateController,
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
                            labelText: isThai ? 'อัตราดอกเบี้ย (%)' : 'Interest Rate (%)',
                            hintText: 'เช่น 5.5',
                            suffixText: isThai ? '%/ปี' : '% p.a.',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  AppDropdownFormField<int>(
                    initialValue: _dueDay,
                    isExpanded: true,
                    dropdownColor: VaultTheme.surface(context),
                    decoration: AdaptiveFormModalShell.inputDecoration(
                      context,
                      labelText: isThai ? 'วันที่ครบกำหนดชำระของทุกเดือน' : 'Monthly Due Day',
                    ),
                    items: List.generate(31, (i) => i + 1)
                        .map((d) => DropdownMenuItem(
                              value: d,
                              child: Text(isThai ? 'ทุกวันที่ $d ของเดือน' : 'Every $d of month'),
                            ))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _dueDay = v);
                    },
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    activeTrackColor: accent.withValues(alpha: 0.45),
                    activeThumbColor: accent,
                    title: Text(
                      isThai ? 'ตัดบัญชีอัตโนมัติทุกเดือน (Auto-pay)' : 'Monthly Auto-Pay',
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: VaultTheme.primaryText(context),
                      ),
                    ),
                    subtitle: Text(
                      isThai
                          ? 'บันทึกค่าใช้จ่ายและตัดยอดหนี้อัตโนมัติตามวันที่กำหนด'
                          : 'Auto post expense and reduce debt on due day',
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 12,
                        color: VaultTheme.secondaryText(context),
                      ),
                    ),
                    value: _autoPay,
                    onChanged: (val) => setState(() => _autoPay = val),
                  ),
                  if (_autoPay) ...[
                    const SizedBox(height: 8),
                    AppDropdownFormField<String>(
                      initialValue: _autoPayAccountId,
                      isExpanded: true,
                      dropdownColor: VaultTheme.surface(context),
                      decoration: AdaptiveFormModalShell.inputDecoration(
                        context,
                        labelText: isThai ? 'บัญชีที่ใช้ตัดชำระอัตโนมัติ' : 'Auto-pay Account',
                      ),
                      items: _availableAccounts
                          .map((a) => DropdownMenuItem(
                                value: a.id,
                                child: Text(a.name, overflow: TextOverflow.ellipsis),
                              ))
                          .toList(),
                      onChanged: (val) => setState(() => _autoPayAccountId = val),
                    ),
                  ],
                  const SizedBox(height: 4),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    activeTrackColor: accent.withValues(alpha: 0.45),
                    activeThumbColor: accent,
                    title: Text(
                      isThai ? 'หนี้สินระยะสั้น (ไม่เกิน 1 ปี)' : 'Short-term Debt (<= 1 year)',
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: VaultTheme.primaryText(context),
                      ),
                    ),
                    subtitle: Text(
                      isThai
                          ? 'ใช้ในการคำนวณอัตราส่วนสภาพคล่องพื้นฐาน'
                          : 'Used for basic liquidity ratio calculation',
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 12,
                        color: VaultTheme.secondaryText(context),
                      ),
                    ),
                    value: _isShortTerm,
                    onChanged: (val) => setState(() => _isShortTerm = val),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _noteController,
                    decoration: AdaptiveFormModalShell.inputDecoration(
                      context,
                      labelText: isThai ? 'บันทึกเพิ่มเติม (ถ้ามี)' : 'Notes (optional)',
                    ),
                  ),
                ],
              ),
            ),
      footer: AdaptiveFormFooter(
        cancelLabel: isThai ? 'ยกเลิก' : 'Cancel',
        submitLabel: isEditing
            ? (isThai ? 'บันทึกการแก้ไข' : 'Save')
            : (isThai ? 'เพิ่มหนี้สิน' : 'Add Debt'),
        isSaving: _isSaving,
        onCancel: () => Navigator.of(context).pop(false),
        onSubmit: _isLoading ? null : _save,
      ),
    );
  }
}
