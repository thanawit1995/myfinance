import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../../core/catalog/bank_catalog.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/vault_theme.dart';
import '../../../../core/widgets/adaptive_form_modal.dart';
import '../../../../core/widgets/app_icon_selector.dart';
import '../../../../core/widgets/category_icon_helper.dart';
import '../../../core/widgets/app_dropdown.dart';

class AddAccountDialog extends ConsumerStatefulWidget {
  final bool isBottomSheet;

  const AddAccountDialog({super.key, this.isBottomSheet = false});

  static Future<bool?> show(BuildContext context) {
    return showAdaptiveFormModal<bool>(
      context: context,
      builder: (context, isBottomSheet) => AddAccountDialog(isBottomSheet: isBottomSheet),
    );
  }

  @override
  ConsumerState<AddAccountDialog> createState() => _AddAccountDialogState();
}

class _AddAccountDialogState extends ConsumerState<AddAccountDialog> {
  static const _uuid = Uuid();
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _bankSearchController = TextEditingController();
  final _initialBalanceController = TextEditingController(text: '0');
  final _closingDayController = TextEditingController(text: '23');
  final _dueDayController = TextEditingController(text: '10');
  final _creditLimitController = TextEditingController(text: '');

  String _accountType = 'bank'; // bank, fcd, offshore, credit_card, cash
  String _currencyCode = 'THB'; // THB, USD
  bool _isDomestic = true;
  String? _selectedIcon;
  String _bankQuery = '';

  @override
  void dispose() {
    _nameController.dispose();
    _bankSearchController.dispose();
    _initialBalanceController.dispose();
    _closingDayController.dispose();
    _dueDayController.dispose();
    _creditLimitController.dispose();
    super.dispose();
  }

  void _applyBankPreset(BankPreset preset, bool isThai) {
    setState(() {
      _selectedIcon = BankCatalog.iconKey(preset.id);
      _nameController.text = isThai ? preset.nameTh : preset.nameEn;
      _accountType = preset.defaultAccountType;
      _currencyCode = preset.defaultCurrency;
      _isDomestic = preset.isDomestic;
    });
  }

  void _onTypeChanged(String? type) {
    if (type == null) return;
    setState(() {
      _accountType = type;
      if (type == 'fcd') {
        _currencyCode = 'USD';
        _isDomestic = true;
      } else if (type == 'offshore') {
        _currencyCode = 'USD';
        _isDomestic = false;
      } else if (type == 'credit_card') {
        _currencyCode = 'THB';
        _isDomestic = true;
      } else {
        _currencyCode = 'THB';
        _isDomestic = true;
      }
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final name = _nameController.text.trim();
    final now = DateTime.now();
    final accountId = _uuid.v4();

    int? closingDay;
    int? dueDay;
    int? creditLimitSatang;

    if (_accountType == 'credit_card') {
      closingDay = int.tryParse(_closingDayController.text.trim()) ?? 23;
      dueDay = int.tryParse(_dueDayController.text.trim()) ?? 10;
      final limitMoney = Money.tryParse(_creditLimitController.text.trim().replaceAll(',', ''));
      if (limitMoney != null && limitMoney.satang > 0) {
        creditLimitSatang = limitMoney.satang;
      }
    }

    final newAccount = AccountsCompanion.insert(
      id: accountId,
      name: name,
      accountType: _accountType,
      currencyCode: _currencyCode,
      isDomestic: _isDomestic,
      closingDay: Value(closingDay),
      dueDay: Value(dueDay),
      creditLimitSatang: Value(creditLimitSatang),
      icon: Value(_selectedIcon),
      isActive: const Value(true),
      createdAt: now,
      updatedAt: now,
    );

    final accDao = ref.read(accountsDaoProvider);
    await accDao.createAccount(newAccount);

    // Initial Balance (if any)
    final initialMoney = Money.tryParse(_initialBalanceController.text.trim().replaceAll(',', ''));
    if (initialMoney != null && initialMoney.satang > 0 && _accountType != 'credit_card') {
      final txDao = ref.read(transactionsDaoProvider);
      final satang = initialMoney.satang;

      // Find an income category
      final categories = await ref.read(categoriesDaoProvider).getActiveCategories('income');
      final catId = categories.isNotEmpty ? categories.first.id : null;

      final initialTx = TransactionsCompanion.insert(
        id: _uuid.v4(),
        transactionType: 'income',
        sourceAccountId: Value(accountId),
        categoryId: Value(catId),
        amountOriginalSatang: satang,
        currencyCode: _currencyCode,
        fxRate: const Value('1.000000'),
        amountThbSatang: satang, // Assuming 1:1 if THB, or base rate
        transactionDate: now,
        note: const Value('ยอดยกมาเริ่มต้น'),
        createdAt: now,
        updatedAt: now,
      );
      await txDao.insertTransaction(initialTx);
    }

    if (mounted) {
      final isThai = Localizations.localeOf(context).languageCode == 'th';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isThai ? 'สร้างบัญชี "$name" เรียบร้อยแล้ว' : 'Account "$name" created successfully')),
      );
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isCreditCard = _accountType == 'credit_card';
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final accent = VaultTheme.accent(context);
    final isDark = VaultTheme.isDark(context);
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final surface = VaultTheme.surface(context);

    final matchedBanks = BankCatalog.search(_bankQuery);

    return AdaptiveFormModalShell(
      isBottomSheet: widget.isBottomSheet,
      title: isThai ? 'เพิ่มบัญชีใหม่' : 'Add New Account',
      leadingIcon: Icons.account_balance_wallet_rounded,
      maxDialogWidth: 500,
      body: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Quick Bank / Wallet / Broker Picker (1-tap auto-fill)
            Text(
              isThai ? 'เลือกด่วน (ธนาคาร / วอลเล็ต / โบรกเกอร์)' : 'Quick Pick (Bank / Wallet / Broker)',
              style: TextStyle(
                fontFamily: VaultTheme.fontFamily,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: secondaryText,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _bankSearchController,
              onChanged: (v) => setState(() => _bankQuery = v),
              style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 13.5),
              decoration: AdaptiveFormModalShell.inputDecoration(
                context,
                labelText: isThai ? 'ค้นหาธนาคาร / แอปการเงิน' : 'Search bank or app',
                hintText: isThai
                    ? 'ค้นหา เช่น กสิกร, SCB, Dime, TrueMoney, KTC...'
                    : 'Search e.g. KBank, SCB, Dime, KTC...',
                prefixIcon: Icon(Icons.search_rounded, size: 19, color: secondaryText),
                suffixIcon: _bankQuery.isNotEmpty
                    ? IconButton(
                        icon: Icon(Icons.close_rounded, size: 18, color: secondaryText),
                        onPressed: () {
                          _bankSearchController.clear();
                          setState(() => _bankQuery = '');
                        },
                      )
                    : null,
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 48,
              child: matchedBanks.isEmpty
                  ? Center(
                      child: Text(
                        isThai ? 'ไม่พบชื่อที่ค้นหา สามารถพิมพ์ชื่อบัญชีเองด้านล่างได้' : 'No match — type your account name below',
                        style: TextStyle(fontSize: 12, color: secondaryText),
                      ),
                    )
                  : ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: matchedBanks.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (ctx, i) {
                        final preset = matchedBanks[i];
                        final key = BankCatalog.iconKey(preset.id);
                        final isPicked = _selectedIcon == key;
                        return InkWell(
                          onTap: () => _applyBankPreset(preset, isThai),
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: isPicked
                                  ? accent.withValues(alpha: isDark ? 0.22 : 0.12)
                                  : VaultTheme.background(context),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isPicked ? accent : VaultTheme.border(context),
                                width: isPicked ? 1.5 : 1,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                CategoryIconHelper.buildIconWidget(key, size: 28),
                                const SizedBox(width: 8),
                                Text(
                                  isThai ? preset.nameTh : preset.nameEn,
                                  style: TextStyle(
                                    fontFamily: VaultTheme.fontFamily,
                                    fontSize: 12.5,
                                    fontWeight: isPicked ? FontWeight.w700 : FontWeight.w600,
                                    color: primaryText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
            const SizedBox(height: 14),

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
                      color: accent.withValues(alpha: isDark ? 0.22 : 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: accent.withValues(alpha: 0.7)),
                    ),
                    child: Center(
                      child: _selectedIcon != null
                          ? CategoryIconHelper.buildIconWidget(
                              _selectedIcon,
                              size: 24,
                              color: accent,
                            )
                          : Icon(
                              isCreditCard ? Icons.credit_card_rounded : Icons.account_balance_wallet_rounded,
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
                        isThai ? 'ไอคอนประจำบัญชี' : 'Account Icon',
                        style: TextStyle(
                          fontFamily: VaultTheme.fontFamily,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: primaryText,
                        ),
                      ),
                      Text(
                        isThai ? 'แตะที่กล่องเพื่อเลือกไอคอนที่ต้องการ' : 'Tap to change icon',
                        style: TextStyle(
                          fontFamily: VaultTheme.fontFamily,
                          fontSize: 11.5,
                          color: secondaryText,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Account Name
            TextFormField(
              controller: _nameController,
              style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 14),
              decoration: AdaptiveFormModalShell.inputDecoration(
                context,
                labelText: isThai ? 'ชื่อบัญชี *' : 'Account Name *',
                hintText: isThai ? 'เช่น กสิกรไทย, K-eSavings, บัตร KTC' : 'e.g. Chase Checking, KBank, KTC Card',
              ),
              validator: (val) {
                if (val == null || val.trim().isEmpty) {
                  return isThai ? 'กรุณากรอกชื่อบัญชี' : 'Please enter an account name';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),

            // Account Type Dropdown
            AppDropdownFormField<String>(
              isExpanded: true,
              dropdownColor: surface,
              style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 13.5),
              decoration: AdaptiveFormModalShell.inputDecoration(
                context,
                labelText: isThai ? 'ประเภทบัญชี *' : 'Account Type *',
              ),
              value: _accountType,
              items: [
                DropdownMenuItem(value: 'bank', child: Text(isThai ? 'บัญชีเงินฝากธนาคาร (Bank)' : 'Bank Account', overflow: TextOverflow.ellipsis)),
                DropdownMenuItem(value: 'fcd', child: Text(isThai ? 'บัญชีเงินตราต่างประเทศ (FCD)' : 'Foreign Currency Deposit (FCD)', overflow: TextOverflow.ellipsis)),
                DropdownMenuItem(value: 'offshore', child: Text(isThai ? 'บัญชีต่างประเทศ (Offshore)' : 'Offshore Account', overflow: TextOverflow.ellipsis)),
                DropdownMenuItem(value: 'credit_card', child: Text(isThai ? 'บัตรเครดิต (Credit Card)' : 'Credit Card', overflow: TextOverflow.ellipsis)),
                DropdownMenuItem(value: 'cash', child: Text(isThai ? 'เงินสด (Cash)' : 'Cash', overflow: TextOverflow.ellipsis)),
              ],
              onChanged: _onTypeChanged,
            ),
            const SizedBox(height: 12),

            // Currency Dropdown
            AppDropdownFormField<String>(
              isExpanded: true,
              dropdownColor: surface,
              style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 13.5),
              decoration: AdaptiveFormModalShell.inputDecoration(
                context,
                labelText: isThai ? 'สกุลเงิน *' : 'Currency *',
              ),
              value: _currencyCode,
              items: [
                DropdownMenuItem(value: 'THB', child: Text(isThai ? 'THB - บาทไทย (฿)' : 'THB - Thai Baht (฿)', overflow: TextOverflow.ellipsis)),
                DropdownMenuItem(value: 'USD', child: Text(isThai ? 'USD - ดอลลาร์สหรัฐ (\$)' : 'USD - US Dollar (\$)', overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (val) {
                if (val != null) {
                  setState(() => _currencyCode = val);
                }
              },
            ),
            const SizedBox(height: 12),

            // Initial Balance (if not credit card)
            if (!isCreditCard)
              TextFormField(
                controller: _initialBalanceController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
                ],
                style: VaultTheme.tabular(fontSize: 14.5, fontWeight: FontWeight.w700, color: primaryText),
                decoration: AdaptiveFormModalShell.inputDecoration(
                  context,
                  labelText: isThai ? 'ยอดยกมาเริ่มต้น' : 'Initial Balance',
                  hintText: '0.00',
                  prefixText: _currencyCode == 'USD' ? r'$ ' : '฿ ',
                  helperText: isThai ? 'ระบบจะลงบันทึกเป็นยอดยกมาเริ่มต้นให้ทันที' : 'Initial balance will be recorded automatically',
                ),
              ),

            // Credit Card specific fields
            if (isCreditCard) ...[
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
                      style: VaultTheme.tabular(fontSize: 14, color: primaryText),
                      decoration: AdaptiveFormModalShell.inputDecoration(
                        context,
                        labelText: isThai ? 'วันตัดรอบบิล (1-31)' : 'Closing Day (1-31)',
                        hintText: '23',
                      ),
                      validator: (val) {
                        final day = int.tryParse(val ?? '');
                        if (day == null || day < 1 || day > 31) {
                          return isThai ? 'ใส่วันที่ 1-31' : 'Enter day 1-31';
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
                      style: VaultTheme.tabular(fontSize: 14, color: primaryText),
                      decoration: AdaptiveFormModalShell.inputDecoration(
                        context,
                        labelText: isThai ? 'วันครบกำหนดชำระ' : 'Payment Due Day',
                        hintText: '10',
                      ),
                      validator: (val) {
                        final day = int.tryParse(val ?? '');
                        if (day == null || day < 1 || day > 31) {
                          return isThai ? 'ใส่วันที่ 1-31' : 'Enter day 1-31';
                        }
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _creditLimitController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
                ],
                style: VaultTheme.tabular(fontSize: 14.5, fontWeight: FontWeight.w600, color: primaryText),
                decoration: AdaptiveFormModalShell.inputDecoration(
                  context,
                  labelText: isThai ? 'วงเงินบัตรเครดิต (บาท)' : 'Credit Limit (THB)',
                  hintText: isThai ? 'เช่น 50000' : 'e.g. 50000',
                  prefixText: '฿ ',
                ),
              ),
            ],
          ],
        ),
      ),
      footer: AdaptiveFormFooter(
        cancelLabel: isThai ? 'ยกเลิก' : 'Cancel',
        submitLabel: isThai ? 'สร้างบัญชี' : 'Create Account',
        onCancel: () => Navigator.of(context).pop(false),
        onSubmit: _submit,
      ),
    );
  }
}
