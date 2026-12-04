import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/vault_theme.dart';
import '../../../../core/widgets/adaptive_form_modal.dart';
import '../../../../core/widgets/app_icon_selector.dart';
import '../../../../core/widgets/category_icon_helper.dart';

class EditCreditCardDialog extends ConsumerStatefulWidget {
  final Account account;
  final bool isBottomSheet;

  const EditCreditCardDialog({
    super.key,
    required this.account,
    this.isBottomSheet = false,
  });

  static Future<bool?> show(BuildContext context, {required Account account}) {
    return showAdaptiveFormModal<bool>(
      context: context,
      builder: (context, isBottomSheet) => EditCreditCardDialog(
        account: account,
        isBottomSheet: isBottomSheet,
      ),
    );
  }

  @override
  ConsumerState<EditCreditCardDialog> createState() => _EditCreditCardDialogState();
}

class _EditCreditCardDialogState extends ConsumerState<EditCreditCardDialog> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameController;
  late final TextEditingController _closingDayController;
  late final TextEditingController _dueDayController;
  late final TextEditingController _creditLimitController;

  bool _isSaving = false;
  String? _selectedIcon;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.account.name);
    _selectedIcon = widget.account.icon;
    _closingDayController = TextEditingController(text: (widget.account.closingDay ?? 23).toString());
    _dueDayController = TextEditingController(text: (widget.account.dueDay ?? 10).toString());

    final limitSatang = widget.account.creditLimitSatang;
    final limitStr = (limitSatang != null && limitSatang > 0)
        ? (limitSatang % 100 == 0
            ? '${limitSatang ~/ 100}'
            : Money(limitSatang).toDecimal.toString())
        : '';
    _creditLimitController = TextEditingController(text: limitStr);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _closingDayController.dispose();
    _dueDayController.dispose();
    _creditLimitController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);
    try {
      final name = _nameController.text.trim();
      final closingDay = int.parse(_closingDayController.text.trim());
      final dueDay = int.parse(_dueDayController.text.trim());

      final limitText = _creditLimitController.text.trim().replaceAll(',', '');
      final limitMoney = Money.tryParse(limitText);
      final creditLimitSatang = (limitMoney != null && limitMoney.satang > 0)
          ? limitMoney.satang
          : null;

      await ref.read(accountsDaoProvider).updateCreditCardDetails(
        id: widget.account.id,
        name: name,
        icon: _selectedIcon,
        closingDay: closingDay,
        dueDay: dueDay,
        creditLimitSatang: creditLimitSatang,
      );

      ref.read(transactionsVersionProvider.notifier).state++;
      ref.invalidate(accountsDaoProvider);

      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('เกิดข้อผิดพลาดในการบันทึก: $e')),
        );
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
    final isLumi = VaultTheme.isLumi(context);
    final accent = isLumi ? const Color(0xFFFF5B9A) : VaultTheme.accent(context);
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);

    final currentClosingDay = int.tryParse(_closingDayController.text.trim()) ?? 23;
    final currentDueDay = int.tryParse(_dueDayController.text.trim()) ?? 10;

    return AdaptiveFormModalShell(
      isBottomSheet: widget.isBottomSheet,
      title: isThai ? 'แก้ไขข้อมูลบัตรเครดิต' : 'Edit Credit Card',
      subtitle: isThai ? 'ปรับแต่งรอบบิลและวันชำระเงิน' : 'Customize cycle & due dates',
      leadingIcon: Icons.credit_card_rounded,
      accentColor: accent,
      maxDialogWidth: 490,
      body: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Icon selector
            Row(
              children: [
                InkWell(
                  onTap: () async {
                    final chosen = await AppIconSelector.show(context, currentIcon: _selectedIcon);
                    if (chosen != null) {
                      setState(() => _selectedIcon = chosen);
                    }
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: accent.withValues(alpha: 0.75)),
                    ),
                    child: Center(
                      child: _selectedIcon != null
                          ? CategoryIconHelper.buildIconWidget(
                              _selectedIcon,
                              size: 24,
                              color: accent,
                            )
                          : Icon(
                              Icons.credit_card_rounded,
                              size: 24,
                              color: accent,
                            ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isThai ? 'ไอคอนบัตร' : 'Card Icon',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: primaryText),
                      ),
                      Text(
                        isThai ? 'แตะเพื่อเปลี่ยนไอคอนบัตรเครดิต' : 'Tap to change icon',
                        style: TextStyle(fontSize: 11.5, color: secondaryText),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // ชื่อบัตร
            TextFormField(
              controller: _nameController,
              style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 14),
              decoration: AdaptiveFormModalShell.inputDecoration(
                context,
                labelText: isThai ? 'ชื่อบัตรเครดิต' : 'Credit Card Name',
                prefixIcon: const Icon(Icons.badge_outlined, size: 19),
              ),
              validator: (v) {
                if (v == null || v.trim().isEmpty) {
                  return isThai ? 'โปรดระบุชื่อบัตรเครดิต' : 'Card name cannot be empty';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),

            // วันตัดรอบ + วันครบกำหนดชำระ
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _closingDayController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(2),
                    ],
                    onChanged: (_) => setState(() {}),
                    style: VaultTheme.tabular(fontSize: 14, color: primaryText),
                    decoration: AdaptiveFormModalShell.inputDecoration(
                      context,
                      labelText: isThai ? 'วันตัดรอบ (1-31)' : 'Closing Day',
                      hintText: '23',
                      prefixIcon: const Icon(Icons.calendar_month_outlined, size: 19),
                    ),
                    validator: (v) {
                      final d = int.tryParse((v ?? '').trim());
                      if (d == null || d < 1 || d > 31) {
                        return isThai ? 'กรอก 1-31' : '1-31 only';
                      }
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    controller: _dueDayController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(2),
                    ],
                    onChanged: (_) => setState(() {}),
                    style: VaultTheme.tabular(fontSize: 14, color: primaryText),
                    decoration: AdaptiveFormModalShell.inputDecoration(
                      context,
                      labelText: isThai ? 'วันชำระ (1-31)' : 'Due Day',
                      hintText: '10',
                      prefixIcon: const Icon(Icons.event_available_outlined, size: 19),
                    ),
                    validator: (v) {
                      final d = int.tryParse((v ?? '').trim());
                      if (d == null || d < 1 || d > 31) {
                        return isThai ? 'กรอก 1-31' : '1-31 only';
                      }
                      return null;
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // วงเงินบัตร (ไม่บังคับ)
            TextFormField(
              controller: _creditLimitController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
              ],
              style: VaultTheme.tabular(fontSize: 14, fontWeight: FontWeight.w600, color: primaryText),
              decoration: AdaptiveFormModalShell.inputDecoration(
                context,
                labelText: isThai ? 'วงเงินบัตรเครดิต (ไม่บังคับ)' : 'Credit Limit (Optional)',
                prefixIcon: const Icon(Icons.account_balance_wallet_outlined, size: 19),
                suffixText: 'THB',
              ),
            ),
            const SizedBox(height: 14),

            // Preview Box
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.09),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: accent.withValues(alpha: 0.25), width: 0.8),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline_rounded, color: accent, size: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      isThai
                          ? 'ตัดรอบบิลทุกวันที่ $currentClosingDay และครบกำหนดชำระวันที่ $currentDueDay ของเดือนถัดไป'
                          : 'Statement closes on day $currentClosingDay · payment due on day $currentDueDay of next month.',
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: primaryText,
                        height: 1.45,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      footer: AdaptiveFormFooter(
        cancelLabel: isThai ? 'ยกเลิก' : 'Cancel',
        submitLabel: isThai ? 'บันทึก' : 'Save',
        isSaving: _isSaving,
        submitColor: accent,
        onCancel: () => Navigator.of(context).pop(false),
        onSubmit: _save,
      ),
    );
  }
}
