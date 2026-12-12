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
import '../../../../l10n/app_localizations.dart';
import '../domain/recurring_engine.dart';
import '../../../core/widgets/app_dropdown.dart';

class RecurringRuleDialog extends ConsumerStatefulWidget {
  final RecurringRule? ruleToEdit;
  final bool isBottomSheet;

  const RecurringRuleDialog({
    super.key,
    this.ruleToEdit,
    this.isBottomSheet = false,
  });

  static Future<bool?> show(BuildContext context, {RecurringRule? rule}) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    if (screenWidth < 600) {
      return showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        builder: (_) => RecurringRuleDialog(
          ruleToEdit: rule,
          isBottomSheet: true,
        ),
      );
    }
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => RecurringRuleDialog(
        ruleToEdit: rule,
        isBottomSheet: false,
      ),
    );
  }

  @override
  ConsumerState<RecurringRuleDialog> createState() => _RecurringRuleDialogState();
}

class _RecurringRuleDialogState extends ConsumerState<RecurringRuleDialog> {
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _titleController;
  late TextEditingController _amountController;
  late TextEditingController _intervalController;
  late TextEditingController _dayOfMonthController;
  late TextEditingController _noteController;

  String _transactionType = 'expense';
  String _frequency = 'monthly';
  String? _sourceAccountId;
  String? _destinationAccountId;
  String? _categoryId;
  DateTime _nextRunDate = DateTime.now();
  DateTime? _endDate;
  bool _autoPost = true;
  bool _isAccrued = false;
  String _workPeriodMode = 'prev_month';
  String? _taxCategory;

  List<Account> _accounts = [];
  List<Category> _categories = [];
  bool _isLoading = true;
  bool _isSaving = false;

  String _formatSatangForInput(int satang) {
    if (satang % 100 == 0) {
      return (satang ~/ 100).toString();
    }
    return Money(satang).toDecimal.toString();
  }

  @override
  void initState() {
    super.initState();
    final item = widget.ruleToEdit;
    final rawNote = item?.note ?? '';
    _isAccrued = rawNote.contains('[accrued]');
    if (rawNote.contains('[work_period:prev_month]')) {
      _workPeriodMode = 'prev_month';
    } else if (rawNote.contains('[work_period:same_month]')) {
      _workPeriodMode = 'same_month';
    } else {
      _workPeriodMode = _isAccrued ? 'prev_month' : 'same_month';
    }
    final taxMatch = RegExp(r'\[tax_cat:([^\]]+)\]').firstMatch(rawNote);
    if (taxMatch != null) {
      _taxCategory = taxMatch.group(1);
    }
    final cleanNote = rawNote
        .replaceAll('[accrued]', '')
        .replaceAll(RegExp(r'\[work_period:[^\]]+\]'), '')
        .replaceAll(RegExp(r'\[tax_cat:[^\]]+\]'), '')
        .replaceAll(RegExp(r'\[(?:dom|day_of_month):\d+\]'), '')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();
    _noteController = TextEditingController(text: cleanNote);

    _titleController = TextEditingController(text: item?.title ?? '');
    _amountController = TextEditingController(
      text: item != null ? _formatSatangForInput(item.amountSatang) : '',
    );
    _intervalController = TextEditingController(
      text: item != null ? item.intervalUnits.toString() : '1',
    );
    _dayOfMonthController = TextEditingController(
      text: item?.dayOfMonth != null ? item!.dayOfMonth.toString() : DateTime.now().day.toString(),
    );

    _transactionType = item?.transactionType ?? 'expense';
    _frequency = item?.frequency ?? 'monthly';
    _sourceAccountId = item?.sourceAccountId;
    _destinationAccountId = item?.destinationAccountId;
    _categoryId = item?.categoryId;
    final initialDay = item?.dayOfMonth ?? DateTime.now().day;
    _nextRunDate = item?.nextRunDate ??
        RecurringEngine.getUpcomingRunDate(
          fromDate: DateTime.now(),
          frequency: _frequency,
          intervalUnits: item?.intervalUnits ?? 1,
          dayOfMonth: initialDay,
        );
    _endDate = item?.endDate;
    _autoPost = item?.autoPost ?? true;

    _loadDependencies();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    _intervalController.dispose();
    _dayOfMonthController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _loadDependencies() async {
    final accs = await ref.read(accountsDaoProvider).getActiveAccounts();
    final cats = await ref
        .read(categoriesDaoProvider)
        .getActiveCategories(_transactionType == 'transfer' ? null : _transactionType);

    if (mounted) {
      setState(() {
        _accounts = accs;
        _categories = cats;
        if ((_sourceAccountId == null || !accs.any((a) => a.id == _sourceAccountId)) &&
            accs.isNotEmpty) {
          _sourceAccountId = accs.first.id;
        }
        if (_destinationAccountId != null && !accs.any((a) => a.id == _destinationAccountId)) {
          _destinationAccountId = null;
        }
        if (_categoryId != null && !cats.any((c) => c.id == _categoryId)) {
          _categoryId = null;
        }
        _isLoading = false;
      });
    }
  }

  Future<void> _onTransactionTypeChanged(String newType) async {
    if (newType == _transactionType) return;
    setState(() {
      _transactionType = newType;
      _categoryId = null;
    });
    if (newType != 'transfer') {
      final cats = await ref.read(categoriesDaoProvider).getActiveCategories(newType);
      if (mounted) {
        setState(() => _categories = cats);
      }
    }
  }

  Future<void> _pickNextRunDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _nextRunDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2050),
    );
    if (picked != null) {
      setState(() {
        _nextRunDate = picked;
        if (_frequency == 'monthly' || _frequency == 'yearly') {
          _dayOfMonthController.text = picked.day.toString();
        }
      });
    }
  }

  Future<void> _pickEndDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _endDate ?? _nextRunDate.add(const Duration(days: 365)),
      firstDate: _nextRunDate,
      lastDate: DateTime(2050),
    );
    if (picked != null) {
      setState(() => _endDate = picked);
    }
  }

  Future<void> _save(AppLocalizations l10n) async {
    if (_isSaving) return;
    if (!_formKey.currentState!.validate()) return;
    if (_sourceAccountId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.recurringFieldSelectAccount)),
      );
      return;
    }

    final parsedMoney = Money.tryParse(_amountController.text.trim());
    if (parsedMoney == null || parsedMoney.satang <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.recurringFieldAmountInvalid)),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final dao = ref.read(recurringTransactionsDaoProvider);
      final amountSatang = parsedMoney.satang;
      final intervalUnits = int.tryParse(_intervalController.text.trim()) ?? 1;
      final dayOfMonth = (_frequency == 'monthly' || _frequency == 'yearly')
          ? int.tryParse(_dayOfMonthController.text.trim())
          : null;

      DateTime effectiveNextRun = _nextRunDate;
      if ((_frequency == 'monthly' || _frequency == 'yearly') && dayOfMonth != null) {
        effectiveNextRun = RecurringEngine.alignToScheduledDay(
          date: _nextRunDate,
          frequency: _frequency,
          dayOfMonth: dayOfMonth,
        );
      }

      String noteText = _noteController.text.trim();
      if (dayOfMonth != null) {
        noteText = '$noteText [dom:$dayOfMonth]'.trim();
      }
      if (_transactionType == 'income') {
        if (_isAccrued) {
          noteText = '$noteText [accrued]'.trim();
        }
        if (_workPeriodMode == 'prev_month') {
          noteText = '$noteText [work_period:prev_month]'.trim();
        } else if (_workPeriodMode == 'same_month') {
          noteText = '$noteText [work_period:same_month]'.trim();
        }
        if (_taxCategory != null && _taxCategory!.isNotEmpty) {
          noteText = '$noteText [tax_cat:$_taxCategory]'.trim();
        }
      }
      final finalNote = noteText.isEmpty ? null : noteText;
      final now = DateTime.now();

      if (widget.ruleToEdit == null) {
        await dao.createRule(
          RecurringRulesCompanion.insert(
            id: const Uuid().v4(),
            title: _titleController.text.trim(),
            transactionType: _transactionType,
            amountSatang: amountSatang,
            currencyCode: 'THB',
            frequency: _frequency,
            intervalUnits: drift.Value(intervalUnits),
            dayOfMonth: drift.Value(dayOfMonth),
            endDate: drift.Value(_endDate),
            nextRunDate: effectiveNextRun,
            autoPost: drift.Value(_autoPost),
            sourceAccountId: _sourceAccountId!,
            destinationAccountId:
                drift.Value(_transactionType == 'transfer' ? _destinationAccountId : null),
            categoryId: drift.Value(_transactionType == 'transfer' ? null : _categoryId),
            note: drift.Value(finalNote),
            isActive: const drift.Value(true),
            createdAt: now,
            updatedAt: now,
          ),
        );
      } else {
        await dao.updateRule(
          RecurringRulesCompanion(
            id: drift.Value(widget.ruleToEdit!.id),
            title: drift.Value(_titleController.text.trim()),
            transactionType: drift.Value(_transactionType),
            amountSatang: drift.Value(amountSatang),
            frequency: drift.Value(_frequency),
            intervalUnits: drift.Value(intervalUnits),
            dayOfMonth: drift.Value(dayOfMonth),
            endDate: drift.Value(_endDate),
            nextRunDate: drift.Value(effectiveNextRun),
            autoPost: drift.Value(_autoPost),
            sourceAccountId: drift.Value(_sourceAccountId!),
            destinationAccountId:
                drift.Value(_transactionType == 'transfer' ? _destinationAccountId : null),
            categoryId: drift.Value(_transactionType == 'transfer' ? null : _categoryId),
            note: drift.Value(finalNote),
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

  InputDecoration _fieldDecoration(
    BuildContext context, {
    required String labelText,
    String? hintText,
    String? suffixText,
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
        fontSize: 13,
        color: VaultTheme.secondaryText(context),
      ),
      hintStyle: TextStyle(
        fontFamily: VaultTheme.fontFamily,
        fontSize: 12.5,
        color: VaultTheme.mutedText(context),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      isDense: true,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: borderColor, width: 0.9),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: borderColor, width: 0.9),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: accentColor, width: 1.5),
      ),
    );
  }

  Widget _buildSectionHeader(BuildContext context, String title, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 15.5, color: VaultTheme.accent(context)),
          const SizedBox(width: 6),
          Text(
            title,
            style: TextStyle(
              fontFamily: VaultTheme.fontFamily,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: VaultTheme.secondaryText(context),
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }

  Color _typeColor(String type, BuildContext context) {
    final isDark = VaultTheme.isDark(context);
    switch (type) {
      case 'income':
        return VaultTheme.positive(context);
      case 'expense':
        return VaultTheme.negative(context);
      default:
        return isDark ? const Color(0xFF60A5FA) : const Color(0xFF1D4ED8);
    }
  }

  Widget _buildTypeSelector(BuildContext context, AppLocalizations l10n) {
    final border = VaultTheme.border(context);
    final surfaceSubtle = VaultTheme.surfaceSubtle(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final isDark = VaultTheme.isDark(context);

    final types = [
      ('expense', l10n.recurringFilterExpense, Icons.arrow_upward_rounded),
      ('income', l10n.recurringFilterIncome, Icons.arrow_downward_rounded),
      ('transfer', l10n.recurringFilterTransfer, Icons.swap_horiz_rounded),
    ];

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: surfaceSubtle,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border.withValues(alpha: 0.65), width: 0.65),
      ),
      child: Row(
        children: types.map((item) {
          final selected = _transactionType == item.$1;
          final color = _typeColor(item.$1, context);
          return Expanded(
            child: InkWell(
              key: Key('recurring_form_type_${item.$1}'),
              onTap: () => _onTransactionTypeChanged(item.$1),
              borderRadius: BorderRadius.circular(11),
              child: Container(
                height: 36,
                decoration: BoxDecoration(
                  color: selected ? color.withValues(alpha: isDark ? 0.24 : 0.14) : Colors.transparent,
                  borderRadius: BorderRadius.circular(11),
                  border: selected ? Border.all(color: color.withValues(alpha: 0.6), width: 0.9) : null,
                ),
                alignment: Alignment.center,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(item.$3, size: 15, color: selected ? color : secondaryText),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        item.$2,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: VaultTheme.fontFamily,
                          fontSize: 12.5,
                          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                          color: selected ? color : secondaryText,
                          height: 1.25,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildFrequencyPills(BuildContext context, AppLocalizations l10n) {
    final border = VaultTheme.border(context);
    final accent = VaultTheme.accent(context);
    final primaryText = VaultTheme.primaryText(context);
    final surfaceSubtle = VaultTheme.surfaceSubtle(context);
    final isDark = VaultTheme.isDark(context);

    final items = [
      ('daily', l10n.recurringFreqDaily),
      ('weekly', l10n.recurringFreqWeekly),
      ('monthly', l10n.recurringFreqMonthly),
      ('yearly', l10n.recurringFreqYearly),
    ];

    return Row(
      children: items.map((item) {
        final selected = _frequency == item.$1;
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: item.$1 == 'yearly' ? 0 : 6),
            child: Material(
              color: selected
                  ? accent.withValues(alpha: isDark ? 0.24 : 0.14)
                  : surfaceSubtle.withValues(alpha: isDark ? 0.55 : 0.7),
              borderRadius: BorderRadius.circular(11),
              child: InkWell(
                key: Key('recurring_form_freq_${item.$1}'),
                onTap: () {
                  setState(() {
                    _frequency = item.$1;
                    final interval = int.tryParse(_intervalController.text.trim()) ?? 1;
                    final dom = int.tryParse(_dayOfMonthController.text.trim());
                    _nextRunDate = RecurringEngine.getUpcomingRunDate(
                      fromDate: DateTime.now(),
                      frequency: _frequency,
                      intervalUnits: interval,
                      dayOfMonth: (_frequency == 'monthly' || _frequency == 'yearly') ? dom : null,
                    );
                  });
                },
                borderRadius: BorderRadius.circular(11),
                child: Container(
                  height: 34,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                      color: selected ? accent : border.withValues(alpha: 0.65),
                      width: selected ? 1.0 : 0.65,
                    ),
                  ),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    item.$2,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 12,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected ? accent : primaryText,
                      height: 1.25,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  String _buildPreviewText(AppLocalizations l10n, bool isThai) {
    final modeText = _autoPost ? l10n.recurringPreviewAuto : l10n.recurringPreviewManual;
    final n = int.tryParse(_intervalController.text.trim()) ?? 1;
    final dom = int.tryParse(_dayOfMonthController.text.trim());

    final String freqText;
    switch (_frequency) {
      case 'daily':
        freqText = n > 1 ? l10n.recurringEveryNDays(n) : l10n.recurringFreqDaily;
        break;
      case 'weekly':
        freqText = n > 1 ? l10n.recurringEveryNWeeks(n) : l10n.recurringFreqWeekly;
        break;
      case 'monthly':
        final base = n > 1 ? l10n.recurringEveryNMonths(n) : l10n.recurringFreqMonthly;
        freqText = (dom != null && dom >= 1 && dom <= 31)
            ? '$base (${l10n.recurringDayOfMonthShort(dom)})'
            : base;
        break;
      case 'yearly':
        freqText = n > 1 ? l10n.recurringEveryNYears(n) : l10n.recurringFreqYearly;
        break;
      default:
        freqText = _frequency;
    }

    final dateStr = DateFormat('d MMM yyyy', isThai ? 'th' : 'en_US').format(_nextRunDate);
    return '$modeText • $freqText • ${l10n.recurringNextShort}: $dateStr';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isEditing = widget.ruleToEdit != null;
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final isDark = VaultTheme.isDark(context);
    final surface = VaultTheme.surface(context);
    final surfaceSubtle = VaultTheme.surfaceSubtle(context);
    final border = VaultTheme.border(context);
    final accent = VaultTheme.accent(context);
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final screenHeight = MediaQuery.sizeOf(context).height;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    final bodyContent = _isLoading
        ? const SizedBox(height: 180, child: Center(child: CircularProgressIndicator()))
        : Form(
            key: _formKey,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final isWide = constraints.maxWidth >= 460;

                  final titleField = TextFormField(
                    key: const Key('recurring_form_title_field'),
                    controller: _titleController,
                    style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 14),
                    decoration: _fieldDecoration(
                      context,
                      labelText: l10n.recurringFieldTitle,
                      hintText: l10n.recurringFieldTitleHint,
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? l10n.recurringFieldTitleRequired : null,
                  );

                  final amountField = TextFormField(
                    key: const Key('recurring_form_amount_field'),
                    controller: _amountController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
                    style: VaultTheme.tabular(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: _typeColor(_transactionType, context),
                    ),
                    decoration: _fieldDecoration(
                      context,
                      labelText: l10n.recurringFieldAmount,
                      hintText: '0.00',
                      suffixText: '฿',
                    ),
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) return l10n.recurringFieldAmountRequired;
                      final m = Money.tryParse(v.trim());
                      if (m == null || m.satang <= 0) return l10n.recurringFieldAmountInvalid;
                      return null;
                    },
                  );

                  final sourceAccDropdown = AppDropdownFormField<String?>(
                    initialValue: _sourceAccountId,
                    isExpanded: true,
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 13.5,
                      color: primaryText,
                    ),
                    dropdownColor: surface,
                    decoration: _fieldDecoration(
                      context,
                      labelText: _transactionType == 'income'
                          ? l10n.recurringFieldToAccount
                          : l10n.recurringFieldFromAccount,
                    ),
                    items: _accounts
                        .map((a) => DropdownMenuItem(
                              value: a.id,
                              child: Text(a.name, overflow: TextOverflow.ellipsis),
                            ))
                        .toList(),
                    onChanged: (val) => setState(() => _sourceAccountId = val),
                  );

                  final destOrCatField = _transactionType == 'transfer'
                      ? AppDropdownFormField<String?>(
                          initialValue: _destinationAccountId,
                          isExpanded: true,
                          style: TextStyle(
                            fontFamily: VaultTheme.fontFamily,
                            fontSize: 13.5,
                            color: primaryText,
                          ),
                          dropdownColor: surface,
                          decoration: _fieldDecoration(
                            context,
                            labelText: l10n.recurringFieldDestAccount,
                          ),
                          items: _accounts
                              .map((a) => DropdownMenuItem(
                                    value: a.id,
                                    child: Text(a.name, overflow: TextOverflow.ellipsis),
                                  ))
                              .toList(),
                          onChanged: (val) => setState(() => _destinationAccountId = val),
                        )
                      : AppDropdownFormField<String?>(
                          initialValue: _categoryId,
                          isExpanded: true,
                          style: TextStyle(
                            fontFamily: VaultTheme.fontFamily,
                            fontSize: 13.5,
                            color: primaryText,
                          ),
                          dropdownColor: surface,
                          decoration: _fieldDecoration(
                            context,
                            labelText: l10n.recurringFieldCategory,
                          ),
                          items: [
                            DropdownMenuItem<String?>(
                              value: null,
                              child: Text(
                                l10n.recurringFieldNoCategory,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            ..._categories.map((c) => DropdownMenuItem(
                                  value: c.id,
                                  child: Text(
                                    isThai ? c.nameTh : c.nameEn,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                )),
                          ],
                          onChanged: (val) => setState(() => _categoryId = val),
                        );

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Section 1: Basic Info
                      _buildSectionHeader(context, l10n.recurringSectionBasic, Icons.receipt_long_outlined),
                      _buildTypeSelector(context, l10n),
                      const SizedBox(height: 10),
                      if (isWide)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 3, child: titleField),
                            const SizedBox(width: 10),
                            Expanded(flex: 2, child: amountField),
                          ],
                        )
                      else ...[
                        titleField,
                        const SizedBox(height: 10),
                        amountField,
                      ],
                      const SizedBox(height: 16),

                      // Section 2: Account & Category
                      _buildSectionHeader(
                        context,
                        l10n.recurringSectionAccount,
                        Icons.account_balance_wallet_outlined,
                      ),
                      if (isWide)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: sourceAccDropdown),
                            const SizedBox(width: 10),
                            Expanded(child: destOrCatField),
                          ],
                        )
                      else ...[
                        sourceAccDropdown,
                        const SizedBox(height: 10),
                        destOrCatField,
                      ],
                      const SizedBox(height: 16),

                      // Section 3: Schedule & Automation
                      _buildSectionHeader(
                        context,
                        l10n.recurringSectionSchedule,
                        Icons.event_repeat_rounded,
                      ),
                      _buildFrequencyPills(context, l10n),
                      const SizedBox(height: 10),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _intervalController,
                              keyboardType: TextInputType.number,
                              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                              onChanged: (_) => setState(() {}),
                              style: VaultTheme.tabular(fontSize: 14, color: primaryText),
                              decoration: _fieldDecoration(
                                context,
                                labelText: l10n.recurringFieldInterval,
                                hintText: '1',
                              ),
                              validator: (v) => (v == null ||
                                      int.tryParse(v.trim()) == null ||
                                      int.parse(v.trim()) <= 0)
                                  ? l10n.recurringFieldIntervalInvalid
                                  : null,
                            ),
                          ),
                          if (_frequency == 'monthly' || _frequency == 'yearly') ...[
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextFormField(
                                key: const Key('recurring_form_dom_field'),
                                controller: _dayOfMonthController,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                  LengthLimitingTextInputFormatter(2),
                                ],
                                onChanged: (val) {
                                  final d = int.tryParse(val.trim());
                                  if (d != null && d >= 1 && d <= 31) {
                                    final interval =
                                        int.tryParse(_intervalController.text.trim()) ?? 1;
                                    setState(() {
                                      _nextRunDate = RecurringEngine.getUpcomingRunDate(
                                        fromDate: DateTime.now(),
                                        frequency: _frequency,
                                        intervalUnits: interval,
                                        dayOfMonth: d,
                                      );
                                    });
                                  } else {
                                    setState(() {});
                                  }
                                },
                                style: VaultTheme.tabular(fontSize: 14, color: primaryText),
                                decoration: _fieldDecoration(
                                  context,
                                  labelText: l10n.recurringFieldDayOfMonth,
                                  hintText: '1–31',
                                ),
                                validator: (v) {
                                  if (v != null && v.trim().isNotEmpty) {
                                    final d = int.tryParse(v.trim());
                                    if (d == null || d < 1 || d > 31) {
                                      return l10n.recurringFieldDayInvalid;
                                    }
                                  }
                                  return null;
                                },
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 10),

                      // Date tiles row
                      Row(
                        children: [
                          Expanded(
                            child: _buildDateTile(
                              context: context,
                              icon: Icons.event_rounded,
                              label: l10n.recurringFieldNextRun,
                              value: DateFormat('d MMM yyyy', isThai ? 'th' : 'en_US')
                                  .format(_nextRunDate),
                              onTap: _pickNextRunDate,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _buildDateTile(
                              context: context,
                              icon: Icons.stop_circle_outlined,
                              label: l10n.recurringFieldEndDate,
                              value: _endDate != null
                                  ? DateFormat('d MMM yyyy', isThai ? 'th' : 'en_US')
                                      .format(_endDate!)
                                  : l10n.recurringFieldNoEndDate,
                              onTap: _pickEndDate,
                              onClear: _endDate != null
                                  ? () => setState(() => _endDate = null)
                                  : null,
                              clearTooltip: l10n.recurringFieldClearEndDate,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),

                      // Auto-Post Switch Tile
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: surfaceSubtle.withValues(alpha: isDark ? 0.55 : 0.75),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: border.withValues(alpha: 0.6), width: 0.65),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    l10n.recurringAutoPostTitle,
                                    style: TextStyle(
                                      fontFamily: VaultTheme.fontFamily,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: primaryText,
                                      height: 1.3,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _autoPost
                                        ? l10n.recurringAutoPostOnDesc
                                        : l10n.recurringAutoPostOffDesc,
                                    style: TextStyle(
                                      fontFamily: VaultTheme.fontFamily,
                                      fontSize: 11.5,
                                      color: secondaryText,
                                      height: 1.3,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Switch(
                              value: _autoPost,
                              onChanged: (val) => setState(() => _autoPost = val),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),

                      // Live Schedule Preview Banner
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: isDark ? 0.14 : 0.09),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: accent.withValues(alpha: 0.35), width: 0.65),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.auto_awesome_outlined, size: 15, color: accent),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                _buildPreviewText(l10n, isThai),
                                style: TextStyle(
                                  fontFamily: VaultTheme.fontFamily,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: primaryText,
                                  height: 1.3,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Section 4: Extra Settings (Accrued/Tax for Income + Note)
                      _buildSectionHeader(context, l10n.recurringSectionExtra, Icons.tune_rounded),
                      if (_transactionType == 'income') ...[
                        _buildIncomeExtraSettings(context, l10n),
                        const SizedBox(height: 10),
                      ],
                      TextFormField(
                        key: const Key('recurring_form_note_field'),
                        controller: _noteController,
                        maxLines: 2,
                        minLines: 1,
                        style: TextStyle(
                          fontFamily: VaultTheme.fontFamily,
                          fontSize: 13.5,
                          color: primaryText,
                        ),
                        decoration: _fieldDecoration(
                          context,
                          labelText: l10n.recurringFieldNote,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          );

    final modalCard = Container(
      decoration: BoxDecoration(
        color: surface,
        borderRadius: widget.isBottomSheet
            ? const BorderRadius.vertical(top: Radius.circular(24))
            : BorderRadius.circular(VaultTheme.cardRadius(context)),
        border: Border.all(color: border.withValues(alpha: 0.8), width: 0.75),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.isBottomSheet) ...[
            const SizedBox(height: 8),
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
          // Sticky Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 10),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: isDark ? 0.2 : 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.repeat_rounded, size: 18, color: accent),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    isEditing ? l10n.recurringFormEditTitle : l10n.recurringFormCreateTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: primaryText,
                      height: 1.3,
                    ),
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.close_rounded, size: 20, color: secondaryText),
                  onPressed: _isSaving ? null : () => Navigator.of(context).pop(false),
                ),
              ],
            ),
          ),
          Divider(height: 1, thickness: 0.6, color: border.withValues(alpha: 0.75)),

          // Scrollable Form Content
          Flexible(child: bodyContent),

          // Sticky Footer
          Divider(height: 1, thickness: 0.6, color: border.withValues(alpha: 0.75)),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(44),
                      side: BorderSide(color: border, width: 0.8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: _isSaving ? null : () => Navigator.of(context).pop(false),
                    child: Text(
                      l10n.priceSyncCancel,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        color: primaryText,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    key: const Key('recurring_form_save_btn'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(44),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: (_isLoading || _isSaving) ? null : () => _save(l10n),
                    child: _isSaving
                        ? SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Theme.of(context).colorScheme.onPrimary,
                            ),
                          )
                        : Text(
                            isEditing ? l10n.recurringBtnSave : l10n.recurringBtnCreate,
                            style: const TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    if (widget.isBottomSheet) {
      return AnimatedPadding(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOut,
        padding: EdgeInsets.only(bottom: bottomInset),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: screenHeight * 0.92),
          child: modalCard,
        ),
      );
    }

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 540,
          maxHeight: screenHeight * 0.90,
        ),
        child: modalCard,
      ),
    );
  }

  Widget _buildDateTile({
    required BuildContext context,
    required IconData icon,
    required String label,
    required String value,
    required VoidCallback onTap,
    VoidCallback? onClear,
    String? clearTooltip,
  }) {
    final border = VaultTheme.border(context);
    final bg = VaultTheme.background(context);
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final accent = VaultTheme.accent(context);

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: border, width: 0.9),
          ),
          child: Row(
            children: [
              Icon(icon, size: 16, color: accent),
              const SizedBox(width: 7),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 10.5,
                        color: secondaryText,
                        height: 1.25,
                      ),
                    ),
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: primaryText,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              if (onClear != null)
                InkWell(
                  onTap: onClear,
                  borderRadius: BorderRadius.circular(12),
                  child: Tooltip(
                    message: clearTooltip ?? '',
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: Icon(Icons.close_rounded, size: 15, color: secondaryText),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildIncomeExtraSettings(BuildContext context, AppLocalizations l10n) {
    final isDark = VaultTheme.isDark(context);
    final surface = VaultTheme.surface(context);
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final accent = VaultTheme.accent(context);
    final amberColor = isDark ? const Color(0xFFFCD34D) : const Color(0xFFB45309);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: VaultTheme.surfaceSubtle(context).withValues(alpha: isDark ? 0.55 : 0.75),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.35), width: 0.75),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.pending_actions_rounded, size: 16, color: amberColor),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  l10n.recurringIncomeSettingsTitle,
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: amberColor,
                    height: 1.3,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.recurringAccruedTitle,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: primaryText,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      l10n.recurringAccruedDesc,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 11,
                        color: secondaryText,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: _isAccrued,
                onChanged: (val) => setState(() => _isAccrued = val),
              ),
            ],
          ),
          const SizedBox(height: 10),
          AppDropdownFormField<String>(
            initialValue: _workPeriodMode,
            isExpanded: true,
            style: TextStyle(fontFamily: VaultTheme.fontFamily, fontSize: 13, color: primaryText),
            dropdownColor: surface,
            decoration: _fieldDecoration(
              context,
              labelText: l10n.recurringWorkPeriodLabel,
            ),
            items: [
              DropdownMenuItem(
                value: 'prev_month',
                child: Text(l10n.recurringWorkPeriodPrev, overflow: TextOverflow.ellipsis),
              ),
              DropdownMenuItem(
                value: 'same_month',
                child: Text(l10n.recurringWorkPeriodSame, overflow: TextOverflow.ellipsis),
              ),
            ],
            onChanged: (val) {
              if (val != null) setState(() => _workPeriodMode = val);
            },
          ),
          const SizedBox(height: 10),
          AppDropdownFormField<String?>(
            initialValue: _taxCategory,
            isExpanded: true,
            style: TextStyle(fontFamily: VaultTheme.fontFamily, fontSize: 13, color: primaryText),
            dropdownColor: surface,
            decoration: _fieldDecoration(
              context,
              labelText: l10n.recurringTaxCategoryLabel,
            ),
            items: [
              DropdownMenuItem<String?>(
                value: null,
                child: Text(l10n.recurringTaxNone, overflow: TextOverflow.ellipsis),
              ),
              DropdownMenuItem<String?>(
                value: '40_1',
                child: Text(l10n.recurringTax40_1, overflow: TextOverflow.ellipsis),
              ),
              DropdownMenuItem<String?>(
                value: '40_2',
                child: Text(l10n.recurringTax40_2, overflow: TextOverflow.ellipsis),
              ),
              DropdownMenuItem<String?>(
                value: '40_4',
                child: Text(l10n.recurringTax40_4, overflow: TextOverflow.ellipsis),
              ),
              DropdownMenuItem<String?>(
                value: 'exempt',
                child: Text(l10n.recurringTaxExempt, overflow: TextOverflow.ellipsis),
              ),
            ],
            onChanged: (val) => setState(() => _taxCategory = val),
          ),
        ],
      ),
    );
  }
}
