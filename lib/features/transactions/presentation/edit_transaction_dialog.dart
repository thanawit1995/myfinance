import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/daos/transactions_dao.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/money/amount_expression_evaluator.dart';
import '../../../../core/money/money.dart';
import '../../../../core/services/widget_service.dart';
import '../../../../core/theme/app_theme_style.dart';
import '../../../../core/theme/vault_theme.dart';
import '../../budget/data/special_project_mode_provider.dart';
import '../../../../core/widgets/adaptive_form_modal.dart';
import '../../../../core/widgets/amount_expression_input_formatter.dart';
import '../../../../core/widgets/calculator_amount_bar.dart';
import '../../../../core/widgets/category_color_helper.dart';
import '../../../../core/widgets/category_icon_helper.dart';
import '../../../../core/widgets/wht_quick_rate_chips.dart';
import '../../../../l10n/app_localizations.dart';
import '../../categories/presentation/category_picker_sheet.dart';
import '../../recurring/domain/recurring_engine.dart';
import '../../recurring/presentation/recurring_rule_dialog.dart';
import '../../../core/widgets/app_dropdown.dart';

class EditTransactionDialog extends ConsumerStatefulWidget {
  final Transaction transaction;
  final bool isBottomSheet;

  const EditTransactionDialog({
    super.key,
    required this.transaction,
    this.isBottomSheet = false,
  });

  static Future<bool?> show(BuildContext context, Transaction transaction) {
    return showAdaptiveFormModal<bool>(
      context: context,
      builder: (context, isBottomSheet) => EditTransactionDialog(
        transaction: transaction,
        isBottomSheet: isBottomSheet,
      ),
    );
  }

  @override
  ConsumerState<EditTransactionDialog> createState() => _EditTransactionDialogState();
}

class _EditTransactionDialogState extends ConsumerState<EditTransactionDialog> {
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _sourceAmountController;
  late TextEditingController _destinationAmountController;
  late TextEditingController _noteController;
  late TextEditingController _tagController;
  late TextEditingController _feeController;
  late TextEditingController _whtController;

  late String _transactionType;
  late String? _selectedAccountId;
  late String? _selectedDestinationAccountId;
  late String? _selectedCategoryId;
  late String? _selectedTaxCategory;
  late DateTime _transactionDate;
  String? _workPeriod;
  bool _isCleared = true;

  List<String> _systemTags = [];
  List<Account> _accounts = [];
  bool _loadingAccounts = true;
  bool _isCalculatorOpen = false;

  RecurringRule? _linkedRule;
  bool _enableRecurring = false;
  String _recurringFrequency = 'monthly';
  int _recurringDayOfMonth = 1;
  int _recurringDayOfWeek = 1;
  bool _recurringAutoPost = true;
  String _recurringWorkPeriodOffset = 'prev_month';

  bool get _isInvestmentTransaction {
    final tag = widget.transaction.tag ?? '';
    return tag.contains('investment_buy:') ||
        tag.contains('investment_sell:') ||
        tag.contains('investment_income:');
  }

  @override
  void initState() {
    super.initState();
    final tx = widget.transaction;
    _transactionType = tx.transactionType;
    _selectedAccountId = tx.sourceAccountId ?? tx.destinationAccountId;
    _selectedDestinationAccountId = tx.destinationAccountId ?? tx.sourceAccountId;
    _selectedCategoryId = tx.categoryId;
    _selectedTaxCategory = tx.taxCategory;
    _transactionDate = tx.transactionDate.toLocal();
    _workPeriod = tx.workPeriod;
    _isCleared = tx.isCleared;
    _recurringDayOfMonth = _transactionDate.day;
    _recurringDayOfWeek = _transactionDate.weekday;
    if (_workPeriod != null && _workPeriod!.contains('-')) {
      final parts = _workPeriod!.split('-');
      final wpYear = int.tryParse(parts[0]);
      final wpMonth = int.tryParse(parts[1]);
      if (wpYear == _transactionDate.year && wpMonth == _transactionDate.month) {
        _recurringWorkPeriodOffset = 'same_month';
      } else {
        _recurringWorkPeriodOffset = 'prev_month';
      }
    } else {
      _recurringWorkPeriodOffset = _isCleared ? 'same_month' : 'prev_month';
    }

    // Filter system tags from user-editable tag input so user doesn't accidentally delete internal keys
    final rawTag = tx.tag ?? '';
    final allTags = rawTag.split(',').map((t) => t.trim()).where((t) => t.isNotEmpty).toList();
    final userTags = <String>[];
    _systemTags = [];
    for (final t in allTags) {
      if (t.startsWith('project:') ||
          t.startsWith('policy:') ||
          t.startsWith('deduction:') ||
          t.startsWith('investment_buy:') ||
          t.startsWith('investment_sell:') ||
          t.startsWith('investment_income:') ||
          t.startsWith('recurring') ||
          t.startsWith('historical_settle') ||
          t.startsWith('account_deleted:') ||
          t.startsWith('debt_payment:') ||
          t.startsWith('รายได้ ') ||
          t.startsWith('รายได้รอบ ')) {
        if (!t.startsWith('รายได้ ') && !t.startsWith('รายได้รอบ ')) {
          if (t == 'recurring_auto') {
            _systemTags.add('recurring_manual_confirmed');
          } else {
            _systemTags.add(t);
          }
        }
      } else {
        userTags.add(t);
      }
    }
    _tagController = TextEditingController(text: userTags.join(', '));
    _noteController = TextEditingController(text: tx.note ?? '');

    _sourceAmountController = TextEditingController(
      text: AmountExpressionEvaluator.formatSatangForInput(tx.amountOriginalSatang),
    );
    _destinationAmountController = TextEditingController();

    _feeController = TextEditingController(
      text: tx.feeThbSatang > 0
          ? AmountExpressionEvaluator.formatSatangForInput(tx.feeThbSatang)
          : '',
    );
    _whtController = TextEditingController(
      text: tx.withholdingTaxSatang > 0
          ? AmountExpressionEvaluator.formatSatangForInput(tx.withholdingTaxSatang)
          : '',
    );

    _sourceAmountController.addListener(() => setState(() {}));
    _destinationAmountController.addListener(() => setState(() {}));

    _loadAccounts();
  }

  Future<void> _loadAccounts() async {
    final accs = await ref.read(accountsDaoProvider).getActiveAccounts();
    RecurringRule? linkedRule;
    final linkedRuleId = widget.transaction.recurringRuleId;
    if (linkedRuleId != null && linkedRuleId.isNotEmpty) {
      linkedRule = await ref.read(recurringTransactionsDaoProvider).getRuleById(linkedRuleId);
    }
    if (!mounted) return;
    setState(() {
      _accounts = accs;
      _linkedRule = linkedRule;
      _loadingAccounts = false;

      final tx = widget.transaction;
      if (tx.transactionType == 'transfer') {
        final src = accs.where((a) => a.id == _selectedAccountId).firstOrNull;
        final dst = accs.where((a) => a.id == _selectedDestinationAccountId).firstOrNull;
        if (src?.currencyCode == 'THB' && dst?.currencyCode == 'USD') {
          _sourceAmountController.text =
              AmountExpressionEvaluator.formatSatangForInput(tx.amountThbSatang);
          _destinationAmountController.text =
              AmountExpressionEvaluator.formatSatangForInput(tx.amountOriginalSatang);
        } else if (src?.currencyCode == 'USD' && dst?.currencyCode == 'THB') {
          _sourceAmountController.text =
              AmountExpressionEvaluator.formatSatangForInput(tx.amountOriginalSatang);
          _destinationAmountController.text =
              AmountExpressionEvaluator.formatSatangForInput(tx.amountThbSatang);
        } else {
          _sourceAmountController.text =
              AmountExpressionEvaluator.formatSatangForInput(tx.amountOriginalSatang);
          _destinationAmountController.text =
              AmountExpressionEvaluator.formatSatangForInput(tx.amountOriginalSatang);
        }
      }
    });
  }

  @override
  void dispose() {
    _sourceAmountController.dispose();
    _destinationAmountController.dispose();
    _noteController.dispose();
    _tagController.dispose();
    _feeController.dispose();
    _whtController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final localDate = _transactionDate.toLocal();
    final picked = await showDatePicker(
      context: context,
      initialDate: localDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
    );
    if (picked != null) {
      if (!mounted) return;
      final time = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(localDate),
      );
      if (!mounted) return;
      setState(() {
        if (time != null) {
          _transactionDate = DateTime(
            picked.year,
            picked.month,
            picked.day,
            time.hour,
            time.minute,
          );
        } else {
          _transactionDate = DateTime(
            picked.year,
            picked.month,
            picked.day,
            localDate.hour,
            localDate.minute,
          );
        }
      });
    }
  }

  Future<void> _pickWorkPeriod() async {
    final now = DateTime.now();
    int curYear = now.year;
    int curMonth = now.month;
    if (_workPeriod != null && _workPeriod!.contains('-')) {
      final parts = _workPeriod!.split('-');
      curYear = int.tryParse(parts[0]) ?? now.year;
      curMonth = int.tryParse(parts[1]) ?? now.month;
    }

    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(curYear, curMonth),
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      helpText: 'เลือกรอบเดือนของรายได้ (Work Period)',
    );

    if (picked != null && mounted) {
      setState(() {
        _workPeriod = '${picked.year}-${picked.month.toString().padLeft(2, '0')}';
      });
    }
  }

  String _getCalculatedFxRateText(String srcCurrency, String dstCurrency) {
    final srcEval = AmountExpressionEvaluator.evaluateForPreview(_sourceAmountController.text.trim());
    final dstEval = AmountExpressionEvaluator.evaluateForPreview(_destinationAmountController.text.trim());
    if (!srcEval.isValid ||
        !dstEval.isValid ||
        srcEval.decimalValue == null ||
        dstEval.decimalValue == null ||
        srcEval.decimalValue! <= Decimal.zero ||
        dstEval.decimalValue! <= Decimal.zero) {
      return '';
    }
    final src = srcEval.decimalValue!;
    final dst = dstEval.decimalValue!;
    if (srcCurrency == 'THB' && dstCurrency == 'USD') {
      final rate = (src / dst).toDecimal(scaleOnInfinitePrecision: 6);
      return '1 USD ≈ ${rate.toStringAsFixed(4)} THB';
    } else if (srcCurrency == 'USD' && dstCurrency == 'THB') {
      final rate = (dst / src).toDecimal(scaleOnInfinitePrecision: 6);
      return '1 USD ≈ ${rate.toStringAsFixed(4)} THB';
    } else {
      final rate = (src / dst).toDecimal(scaleOnInfinitePrecision: 6);
      return '1 $dstCurrency ≈ ${rate.toStringAsFixed(4)} $srcCurrency';
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final srcAccount = _accounts.where((a) => a.id == _selectedAccountId).firstOrNull;
    final dstAccount = _transactionType == 'transfer'
        ? _accounts.where((a) => a.id == _selectedDestinationAccountId).firstOrNull
        : null;

    final srcCurrency = srcAccount?.currencyCode ?? widget.transaction.currencyCode;
    final dstCurrency = dstAccount?.currencyCode ?? srcCurrency;

    int amountOriginalSatang;
    int amountThbSatang;
    String currencyCode;
    String fxRate;

    if (_transactionType == 'transfer' && srcCurrency != dstCurrency) {
      final srcEval = AmountExpressionEvaluator.evaluate(_sourceAmountController.text.trim());
      final dstEval = AmountExpressionEvaluator.evaluate(_destinationAmountController.text.trim());
      if (!srcEval.isValid ||
          !dstEval.isValid ||
          srcEval.satang == null ||
          dstEval.satang == null ||
          srcEval.satang! <= 0 ||
          dstEval.satang! <= 0 ||
          srcEval.decimalValue == null ||
          dstEval.decimalValue == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('กรุณาระบุจำนวนเงินทั้งต้นทางและปลายทางให้มากกว่า 0')),
        );
        return;
      }

      if (srcCurrency == 'THB' && dstCurrency == 'USD') {
        currencyCode = 'USD';
        amountOriginalSatang = dstEval.satang!;
        amountThbSatang = srcEval.satang!;
        final calculatedRate =
            (srcEval.decimalValue! / dstEval.decimalValue!).toDecimal(scaleOnInfinitePrecision: 6);
        fxRate = calculatedRate.toStringAsFixed(6);
      } else if (srcCurrency == 'USD' && dstCurrency == 'THB') {
        currencyCode = 'USD';
        amountOriginalSatang = srcEval.satang!;
        amountThbSatang = dstEval.satang!;
        final calculatedRate =
            (dstEval.decimalValue! / srcEval.decimalValue!).toDecimal(scaleOnInfinitePrecision: 6);
        fxRate = calculatedRate.toStringAsFixed(6);
      } else {
        currencyCode = dstCurrency != 'THB' ? dstCurrency : srcCurrency;
        amountOriginalSatang = dstEval.satang!;
        amountThbSatang = srcEval.satang!;
        final calculatedRate =
            (srcEval.decimalValue! / dstEval.decimalValue!).toDecimal(scaleOnInfinitePrecision: 6);
        fxRate = calculatedRate.toStringAsFixed(6);
      }
    } else {
      final amountEval = AmountExpressionEvaluator.evaluate(_sourceAmountController.text.trim());
      if (!amountEval.isValid || amountEval.satang == null || amountEval.satang! <= 0) {
        final l10n = AppLocalizations.of(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              amountEval.isDivisionByZero
                  ? (l10n?.calculatorDivByZeroError ?? 'หารด้วย 0 ไม่ได้')
                  : 'กรุณาระบุจำนวนเงินที่มากกว่า 0',
            ),
          ),
        );
        return;
      }
      amountOriginalSatang = amountEval.satang!;
      currencyCode = srcCurrency;
      if (currencyCode == 'THB') {
        amountThbSatang = amountOriginalSatang;
        fxRate = '1.000000';
      } else {
        fxRate = widget.transaction.fxRate;
        final fxDecimal = Decimal.tryParse(fxRate) ?? Decimal.one;
        amountThbSatang = (Decimal.fromInt(amountOriginalSatang) * fxDecimal).round().toBigInt().toInt();
      }
    }

    final feeEval = AmountExpressionEvaluator.evaluate(_feeController.text.trim());
    final feeSatang = _transactionType == 'transfer' && feeEval.isValid && (feeEval.satang ?? 0) > 0
        ? feeEval.satang!
        : 0;

    final note = _noteController.text.trim();
    final userEnteredTags = _tagController.text
        .split(',')
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toList();

    final combinedTags = <String>[...userEnteredTags];

    // If income has workPeriod, format period tag
    if (_transactionType == 'income' && _workPeriod != null && _workPeriod!.trim().isNotEmpty) {
      final periodTag = TransactionsDao.formatPeriodToTag(_workPeriod!);
      if (!combinedTags.contains(periodTag)) {
        combinedTags.add(periodTag);
      }
    }

    // Preserve system tags
    for (final st in _systemTags) {
      if (!combinedTags.contains(st)) {
        combinedTags.add(st);
      }
    }

    final finalTag = combinedTags.isEmpty ? null : combinedTags.join(', ');

    final whtEval = AmountExpressionEvaluator.evaluate(_whtController.text.trim());
    final whtSatang = whtEval.isValid && (whtEval.satang ?? 0) > 0 ? whtEval.satang! : 0;

    final resolvedAccountId = _selectedAccountId ?? widget.transaction.sourceAccountId ?? widget.transaction.destinationAccountId;
    final isCrossCurrencyNow = _transactionType == 'transfer' && srcCurrency != dstCurrency;
    final shouldCreateRecurring = _enableRecurring &&
        _linkedRule == null &&
        !_isInvestmentTransaction &&
        !isCrossCurrencyNow;

    if (shouldCreateRecurring) {
      final l10n = AppLocalizations.of(context)!;
      if (resolvedAccountId == null ||
          (_transactionType == 'transfer' && _selectedDestinationAccountId == null)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.editTxRecurringSelectAccount)),
        );
        return;
      }
    }

    String? newRuleId;
    String? newOccurrenceKey;
    final now = DateTime.now();

    if (shouldCreateRecurring) {
      newRuleId = const Uuid().v4();
      newOccurrenceKey = RecurringEngine.occurrenceKeyFor(_recurringFrequency, _transactionDate);
      final nextRunDate = RecurringEngine.computeFirstNextRunDateForExistingTransaction(
        frequency: _recurringFrequency,
        intervalUnits: 1,
        transactionDate: _transactionDate,
        referenceNow: now,
        dayOfMonth: _recurringFrequency == 'monthly'
            ? _recurringDayOfMonth
            : (_recurringFrequency == 'yearly' ? _transactionDate.day : null),
        dayOfWeek: _recurringFrequency == 'weekly' ? _recurringDayOfWeek : null,
      );

      final isThai = Localizations.localeOf(context).languageCode == 'th';
      final ruleTitle = note.isNotEmpty
          ? note
          : (isThai
              ? 'รายการประจำ (${Money(amountThbSatang).format(symbol: '฿')})'
              : 'Recurring (${Money(amountThbSatang).format(symbol: '฿')})');

      String? ruleNote = note.isNotEmpty ? note : null;
      if (_transactionType == 'income') {
        final metaTags = [
          '[work_period:$_recurringWorkPeriodOffset]',
          '[tax_cat:${_selectedTaxCategory ?? '40_1'}]',
          if (!_isCleared) '[accrued]',
        ].join(' ');
        ruleNote = ruleNote != null ? '$ruleNote $metaTags' : metaTags;
      }

      await ref.read(recurringTransactionsDaoProvider).createRule(
        RecurringRulesCompanion.insert(
          id: newRuleId,
          title: ruleTitle,
          transactionType: _transactionType,
          sourceAccountId: resolvedAccountId!,
          destinationAccountId: _transactionType == 'transfer'
              ? Value(_selectedDestinationAccountId)
              : const Value(null),
          categoryId: _transactionType != 'transfer' ? Value(_selectedCategoryId) : const Value(null),
          amountSatang: amountOriginalSatang,
          currencyCode: currencyCode,
          frequency: _recurringFrequency,
          intervalUnits: const Value(1),
          dayOfMonth: Value(_recurringFrequency == 'monthly'
              ? _recurringDayOfMonth
              : (_recurringFrequency == 'yearly' ? _transactionDate.day : null)),
          nextRunDate: nextRunDate,
          autoPost: Value(_recurringAutoPost),
          lastPostedDate: Value(_transactionDate),
          isActive: const Value(true),
          note: Value(ruleNote),
          createdAt: now,
          updatedAt: now,
        ),
      );
    }

    final updatedTx = TransactionsCompanion(
      id: Value(widget.transaction.id),
      transactionType: Value(_transactionType),
      sourceAccountId: Value(_transactionType == 'income' && !_isCleared ? null : resolvedAccountId),
      destinationAccountId: _transactionType == 'transfer' ? Value(_selectedDestinationAccountId) : Value(_transactionType == 'income' && !_isCleared ? null : resolvedAccountId),
      categoryId: _transactionType != 'transfer' ? Value(_selectedCategoryId) : const Value(null),
      amountOriginalSatang: Value(amountOriginalSatang),
      currencyCode: Value(currencyCode),
      amountThbSatang: Value(amountThbSatang),
      fxRate: Value(fxRate),
      feeThbSatang: Value(feeSatang),
      taxCategory: Value(_transactionType == 'income' ? _selectedTaxCategory : null),
      withholdingTaxSatang: Value(_transactionType == 'income' ? whtSatang : 0),
      tag: Value(finalTag),
      note: Value(note.isEmpty ? null : note),
      transactionDate: Value(_transactionDate),
      workPeriod: Value(_transactionType == 'income' ? _workPeriod : null),
      expectedAmountSatang: Value(_transactionType == 'income' ? widget.transaction.expectedAmountSatang : null),
      isCleared: Value(_transactionType == 'income' ? _isCleared : true),
      recurringRuleId: newRuleId != null ? Value(newRuleId) : const Value.absent(),
      occurrenceKey: newOccurrenceKey != null ? Value(newOccurrenceKey) : const Value.absent(),
      updatedAt: Value(now),
    );

    final success = await ref.read(transactionsDaoProvider).updateTransaction(updatedTx);
    if (success) {
      ref.read(transactionsVersionProvider.notifier).state++;
    }

    // If investment transaction, recalculate FIFO
    final oldTag = widget.transaction.tag;
    if (oldTag != null) {
      if (oldTag.startsWith('investment_buy:')) {
        final assetId = oldTag.substring('investment_buy:'.length);
        await ref.read(investmentsDaoProvider).recalculateFifoForAsset(assetId);
      } else if (oldTag.startsWith('investment_sell:')) {
        final assetId = oldTag.substring('investment_sell:'.length);
        await ref.read(investmentsDaoProvider).recalculateFifoForAsset(assetId);
      }
    }

    // Update Widget
    _updateWidget();

    if (mounted) {
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('บันทึกการแก้ไขรายการเรียบร้อยแล้ว')),
        );
        Navigator.of(context).pop(true);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('เกิดข้อผิดพลาดในการแก้ไขรายการ')),
        );
      }
    }
  }

  Future<void> _delete() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ลบรายการ'),
        content: const Text('คุณต้องการลบรายการนี้ใช่หรือไม่? (จะบันทึกลง Audit Log)'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('ยกเลิก')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('ลบรายการ'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await ref.read(transactionsDaoProvider).softDeleteTransaction(widget.transaction.id);

      // If investment transaction, soft-delete lot and recalculate FIFO
      await ref.read(investmentsDaoProvider).handleInvestmentTransactionDeleted(
        widget.transaction.id,
        widget.transaction.tag,
      );

      _updateWidget();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('ลบรายการเรียบร้อยแล้ว')),
        );
        Navigator.of(context).pop(true);
      }
    }
  }

  Future<void> _duplicate() async {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.copy_rounded, color: VaultTheme.accent(ctx), size: 22),
            const SizedBox(width: 8),
            Text(isThai ? 'ทำซ้ำรายการนี้?' : 'Duplicate Transaction?'),
          ],
        ),
        content: Text(
          isThai
              ? 'ต้องการทำซ้ำรายการ "${widget.transaction.note?.isNotEmpty == true ? widget.transaction.note : (isThai ? "ธุรกรรม" : "Transaction")}" เป็นรายการของวันนี้หรือไม่?'
              : 'Do you want to duplicate this transaction for today?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(isThai ? 'ยกเลิก' : 'Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: VaultTheme.accent(ctx)),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(isThai ? 'ทำซ้ำทันที' : 'Duplicate'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      final newTx = await ref.read(transactionsDaoProvider).duplicateTransaction(widget.transaction.id);
      if (newTx != null && mounted) {
        Navigator.of(context).pop(true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isThai ? 'ทำซ้ำรายการเรียบร้อยแล้ว' : 'Transaction duplicated successfully'),
            backgroundColor: VaultTheme.positive(context),
          ),
        );
      }
    }
  }

  Future<void> _updateWidget() async {
    try {
      if (!mounted) return;
      final isThai = Localizations.localeOf(context).languageCode == 'th';
      final isDark = VaultTheme.isDark(context);
      final isLumi = VaultTheme.isLumi(context);
      await WidgetService.syncFromDatabase(
        budgetsDao: ref.read(budgetsDaoProvider),
        transactionsDao: ref.read(transactionsDaoProvider),
        categoriesDao: ref.read(categoriesDaoProvider),
        projectsDao: ref.read(projectsDaoProvider),
        specialProjectState: ref.read(specialProjectModeProvider),
        themeStyle: isLumi ? AppThemeStyle.lumi : AppThemeStyle.vault,
        themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
        isDark: isDark,
        isThai: isThai,
      );
    } catch (_) {}
  }

  Widget _buildTypeBadge(BuildContext context) {
    final isDark = VaultTheme.isDark(context);
    final Color color;
    final String label;
    final IconData icon;

    if (_transactionType == 'expense') {
      color = VaultTheme.negative(context);
      label = 'รายจ่าย';
      icon = Icons.arrow_upward_rounded;
    } else if (_transactionType == 'income') {
      color = VaultTheme.positive(context);
      label = 'รายรับ';
      icon = Icons.arrow_downward_rounded;
    } else {
      color = isDark ? const Color(0xFF93C5FD) : const Color(0xFF1D4ED8);
      label = 'โอนเงิน';
      icon = Icons.swap_horiz_rounded;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.22 : 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.45), width: 0.8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 3),
          Text(
            label,
            style: TextStyle(
              fontFamily: VaultTheme.fontFamily,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDatePicker(ThemeData theme) {
    return InkWell(
      onTap: _pickDate,
      borderRadius: BorderRadius.circular(12),
      child: InputDecorator(
        decoration: AdaptiveFormModalShell.inputDecoration(
          context,
          labelText: 'วันที่และเวลา',
          suffixIcon: Icon(Icons.edit_calendar_rounded, size: 18, color: VaultTheme.secondaryText(context)),
        ),
        child: Row(
          children: [
            Icon(Icons.calendar_today_rounded, size: 15, color: VaultTheme.secondaryText(context)),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                DateFormat('d MMMM yyyy, HH:mm', 'th').format(_transactionDate.toLocal()),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: VaultTheme.fontFamily,
                  fontSize: 13.5,
                  color: VaultTheme.primaryText(context),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showAccountPickerSheet(BuildContext context, {bool isDestination = false}) async {
    final accounts = isDestination
        ? _accounts.where((a) => a.id != _selectedAccountId).toList()
        : _accounts;

    final selectedId = isDestination ? _selectedDestinationAccountId : _selectedAccountId;

    final chosen = await showModalBottomSheet<Account>(
      context: context,
      backgroundColor: VaultTheme.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Row(
                  children: [
                    Text(
                      isDestination ? 'เลือกบัญชีปลายทาง' : 'เลือกบัญชีที่ทำรายการ',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: accounts.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (_, index) {
                    final acc = accounts[index];
                    final isSelected = acc.id == selectedId;
                    final isCreditCard = acc.accountType == 'credit_card';

                    return ListTile(
                      leading: Builder(
                        builder: (context) {
                          if (acc.icon != null && acc.icon!.startsWith('data:image')) {
                            return SizedBox(
                              width: 36,
                              height: 36,
                              child: CategoryIconHelper.buildIconWidget(acc.icon, size: 36),
                            );
                          }
                          return CircleAvatar(
                            radius: 18,
                            backgroundColor: (isCreditCard ? Colors.deepOrange : Colors.blue).withValues(alpha: 0.12),
                            child: CategoryIconHelper.buildIconWidget(
                              acc.icon ?? (isCreditCard ? 'credit_card' : 'account_balance_wallet'),
                              size: 20,
                              color: isCreditCard ? Colors.deepOrange : Colors.blue,
                            ),
                          );
                        },
                      ),
                      title: Text(
                        acc.name,
                        style: TextStyle(
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                      subtitle: Text(
                        '${acc.currencyCode} • ${isCreditCard ? "บัตรเครดิต" : "บัญชีเงินฝาก"}',
                        style: const TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                      trailing: isSelected
                          ? Icon(Icons.check_circle, color: VaultTheme.accent(context), size: 22)
                          : null,
                      onTap: () => Navigator.of(ctx).pop(acc),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );

    if (chosen != null) {
      setState(() {
        if (isDestination) {
          _selectedDestinationAccountId = chosen.id;
        } else {
          _selectedAccountId = chosen.id;
          if (_selectedDestinationAccountId == chosen.id) {
            final remaining = _accounts.where((a) => a.id != chosen.id).toList();
            _selectedDestinationAccountId = remaining.isNotEmpty ? remaining.first.id : null;
          }
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (_loadingAccounts) {
      return const AlertDialog(
        content: SizedBox(
          height: 100,
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    final srcAcc = _accounts.where((a) => a.id == _selectedAccountId).firstOrNull;
    final dstAcc = _accounts.where((a) => a.id == _selectedDestinationAccountId).firstOrNull;
    final isCrossCurrencyTransfer = _transactionType == 'transfer' &&
        srcAcc != null &&
        dstAcc != null &&
        srcAcc.currencyCode != dstAcc.currencyCode;

    final isDark = VaultTheme.isDark(context);
    final accent = VaultTheme.accent(context);
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final border = VaultTheme.border(context);
    final surface = VaultTheme.surface(context);
    final accruedColor = isDark ? Colors.amber.shade300 : Colors.amber.shade900;

    return AdaptiveFormModalShell(
      isBottomSheet: widget.isBottomSheet,
      title: 'แก้ไขรายการ',
      maxDialogWidth: 540,
      titleTrailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildTypeBadge(context),
          const SizedBox(width: 2),
          IconButton(
            icon: Icon(Icons.copy_rounded, color: accent, size: 19),
            tooltip: 'ทำซ้ำรายการนี้ (Duplicate)',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            onPressed: _duplicate,
          ),
          IconButton(
            icon: Icon(Icons.delete_outline_rounded, color: VaultTheme.negative(context), size: 20),
            tooltip: 'ลบรายการนี้',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            onPressed: _delete,
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. Transaction Title / Note
            TextFormField(
              controller: _noteController,
              style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 14),
              decoration: AdaptiveFormModalShell.inputDecoration(
                context,
                labelText: 'ชื่อ transaction / บันทึก',
                hintText: 'เช่น ข้าวเที่ยง, เงินเดือน, เติมน้ำมัน',
              ),
            ),
            const SizedBox(height: 10),

            // 2. Transfer Accounts Dropdowns (Placed above Amount for transfers so dual-currency reacts)
            if (_transactionType == 'transfer') ...[
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () => _showAccountPickerSheet(context, isDestination: false),
                      borderRadius: BorderRadius.circular(12),
                      child: InputDecorator(
                        decoration: AdaptiveFormModalShell.inputDecoration(
                          context,
                          labelText: 'จากบัญชีต้นทาง',
                          suffixIcon: Icon(Icons.expand_more_rounded, size: 20, color: secondaryText),
                        ),
                        child: Text(
                          srcAcc != null ? '${srcAcc.name} (${srcAcc.currencyCode})' : 'เลือกบัญชี',
                          style: TextStyle(
                            fontFamily: VaultTheme.fontFamily,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: primaryText,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Icon(Icons.arrow_forward_rounded, size: 16, color: secondaryText),
                  ),
                  Expanded(
                    child: InkWell(
                      onTap: () => _showAccountPickerSheet(context, isDestination: true),
                      borderRadius: BorderRadius.circular(12),
                      child: InputDecorator(
                        decoration: AdaptiveFormModalShell.inputDecoration(
                          context,
                          labelText: 'ไปยังบัญชีปลายทาง',
                          suffixIcon: Icon(Icons.expand_more_rounded, size: 20, color: secondaryText),
                        ),
                        child: Text(
                          dstAcc != null ? '${dstAcc.name} (${dstAcc.currencyCode})' : 'เลือกบัญชี',
                          style: TextStyle(
                            fontFamily: VaultTheme.fontFamily,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: primaryText,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
            ],

            // 3. Amount Field(s)
            if (isCrossCurrencyTransfer) ...[
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _sourceAmountController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                      inputFormatters: const [
                        AmountExpressionInputFormatter(maxDecimalDigits: 2),
                      ],
                      style: VaultTheme.tabular(fontSize: 14, fontWeight: FontWeight.w700, color: primaryText),
                      decoration: AdaptiveFormModalShell.inputDecoration(
                        context,
                        labelText: 'เงินต้นทาง (${srcAcc.currencyCode}) *',
                        prefixText: srcAcc.currencyCode == 'USD' ? r'$ ' : '฿ ',
                      ),
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) return 'กรุณาระบุ';
                        final eval = AmountExpressionEvaluator.evaluate(val.trim());
                        if (eval.isDivisionByZero) {
                          return AppLocalizations.of(context)?.calculatorDivByZeroError ?? 'หารด้วย 0 ไม่ได้';
                        }
                        if (!eval.isValid || (eval.satang ?? 0) <= 0) return '> 0';
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextFormField(
                      controller: _destinationAmountController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                      inputFormatters: const [
                        AmountExpressionInputFormatter(maxDecimalDigits: 2),
                      ],
                      style: VaultTheme.tabular(fontSize: 14, fontWeight: FontWeight.w700, color: primaryText),
                      decoration: AdaptiveFormModalShell.inputDecoration(
                        context,
                        labelText: 'เงินปลายทาง (${dstAcc.currencyCode}) *',
                        prefixText: dstAcc.currencyCode == 'USD' ? r'$ ' : '฿ ',
                      ),
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) return 'กรุณาระบุ';
                        final eval = AmountExpressionEvaluator.evaluate(val.trim());
                        if (eval.isDivisionByZero) {
                          return AppLocalizations.of(context)?.calculatorDivByZeroError ?? 'หารด้วย 0 ไม่ได้';
                        }
                        if (!eval.isValid || (eval.satang ?? 0) <= 0) return '> 0';
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              if (_getCalculatedFxRateText(srcAcc.currencyCode, dstAcc.currencyCode).isNotEmpty) ...[
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Text(
                    '💱 เรตคำนวณ: ${_getCalculatedFxRateText(srcAcc.currencyCode, dstAcc.currencyCode)}',
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: accent,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 10),
            ] else ...[
              TextFormField(
                controller: _sourceAmountController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                textInputAction: TextInputAction.done,
                inputFormatters: const [
                  AmountExpressionInputFormatter(maxDecimalDigits: 2),
                ],
                style: VaultTheme.tabular(fontSize: 15, fontWeight: FontWeight.w700, color: primaryText),
                decoration: AdaptiveFormModalShell.inputDecoration(
                  context,
                  labelText: 'จำนวนเงิน *',
                  prefixText: (srcAcc?.currencyCode ?? widget.transaction.currencyCode) == 'USD' ? r'$ ' : '฿ ',
                  suffixIcon: IconButton(
                    key: const Key('edit_tx_calc_toggle'),
                    tooltip: AppLocalizations.of(context)?.calculatorToggleTooltip ?? 'เครื่องคิดเลข',
                    icon: Icon(
                      _isCalculatorOpen ? Icons.calculate_rounded : Icons.calculate_outlined,
                      size: 20,
                      color: (_isCalculatorOpen ||
                              AmountExpressionEvaluator.hasOperator(_sourceAmountController.text))
                          ? accent
                          : secondaryText,
                    ),
                    onPressed: () {
                      setState(() {
                        _isCalculatorOpen = !_isCalculatorOpen;
                      });
                    },
                  ),
                ),
                onFieldSubmitted: (_) {
                  if (!AmountExpressionEvaluator.hasOperator(_sourceAmountController.text)) return;
                  final next = AmountExpressionEvaluator.applyEquals(_sourceAmountController.text);
                  if (next != _sourceAmountController.text) {
                    _sourceAmountController.value = TextEditingValue(
                      text: next,
                      selection: TextSelection.collapsed(offset: next.length),
                    );
                  }
                },
                validator: (val) {
                  if (val == null || val.trim().isEmpty) return 'กรุณากรอกจำนวนเงิน';
                  final eval = AmountExpressionEvaluator.evaluate(val.trim());
                  if (eval.isDivisionByZero) {
                    return AppLocalizations.of(context)?.calculatorDivByZeroError ?? 'หารด้วย 0 ไม่ได้';
                  }
                  if (!eval.isValid || (eval.satang ?? 0) <= 0) return 'จำนวนเงินต้องมากกว่า 0';
                  return null;
                },
              ),
              CalculatorAmountBar(
                controller: _sourceAmountController,
                currencySymbol:
                    (srcAcc?.currencyCode ?? widget.transaction.currencyCode) == 'USD' ? r'$' : '฿',
                isExpanded: _isCalculatorOpen,
                accentColor: accent,
              ),
              const SizedBox(height: 10),
            ],

            // 4. Category (Non-transfer)
            if (_transactionType != 'transfer') ...[
              FutureBuilder<List<Category>>(
                future: ref.read(categoriesDaoProvider).getActiveCategories(_transactionType),
                builder: (context, snapshot) {
                  final categories = snapshot.data ?? [];
                  final selectedCat = categories.where((c) => c.id == _selectedCategoryId).firstOrNull;
                  final name = selectedCat?.nameTh ?? 'เลือกหมวดหมู่';

                  return InkWell(
                    onTap: () async {
                      final chosen = await CategoryPickerSheet.show(
                        context,
                        categoryType: _transactionType,
                        selectedCategoryId: _selectedCategoryId,
                      );
                      if (chosen != null && mounted) {
                        setState(() {
                          _selectedCategoryId = chosen.id;
                          if (_transactionType == 'income') {
                            if (chosen.taxIncomeType != null && chosen.taxIncomeType!.isNotEmpty) {
                              if (chosen.taxIncomeType == '40_4') {
                                _selectedTaxCategory = '40_4_interest';
                              } else {
                                _selectedTaxCategory = chosen.taxIncomeType;
                              }
                            } else {
                              final catName = '${chosen.nameTh} ${chosen.nameEn}'.toLowerCase();
                              if (catName.contains('รับจ้าง') || catName.contains('เวร') || catName.contains('เงินเดือน')) {
                                _selectedTaxCategory = '40_1';
                              } else if (catName.contains('ดอกเบี้ย') || catName.contains('ปันผล')) {
                                _selectedTaxCategory = '40_4_interest';
                              } else if (catName.contains('รายรับอื่นๆ')) {
                                _selectedTaxCategory = 'non_taxable';
                              }
                            }
                          }
                        });
                      }
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: InputDecorator(
                      decoration: AdaptiveFormModalShell.inputDecoration(
                        context,
                        labelText: 'หมวดหมู่',
                        prefixIcon: selectedCat != null
                            ? Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                child: CategoryColorHelper.buildCategorySquircleBadge(
                                  context,
                                  icon: selectedCat.icon,
                                  color: CategoryColorHelper.getColor(
                                    selectedCat.color,
                                    categoryName: selectedCat.nameTh,
                                    iconName: selectedCat.icon,
                                  ),
                                  size: 24,
                                  iconSize: 14,
                                ),
                              )
                            : Icon(Icons.category_outlined, size: 18, color: secondaryText),
                        suffixIcon: Icon(Icons.chevron_right_rounded, size: 19, color: secondaryText),
                      ).copyWith(
                        prefixIconConstraints: const BoxConstraints(minWidth: 36),
                      ),
                      child: Text(
                        name,
                        style: TextStyle(
                          fontFamily: VaultTheme.fontFamily,
                          fontSize: 13.5,
                          color: primaryText,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 10),

              // Account Selector for Non-transfer
              InkWell(
                onTap: () => _showAccountPickerSheet(context, isDestination: false),
                borderRadius: BorderRadius.circular(12),
                child: InputDecorator(
                  decoration: AdaptiveFormModalShell.inputDecoration(
                    context,
                    labelText: 'บัญชี',
                    prefixIcon: Padding(
                      padding: const EdgeInsets.only(left: 10, right: 6),
                      child: Builder(
                        builder: (context) {
                          final iconStr = srcAcc?.icon ??
                              (srcAcc?.accountType == 'credit_card' ? 'credit_card' : 'account_balance_wallet');
                          return SizedBox(
                            width: 20,
                            height: 20,
                            child: Center(
                              child: CategoryIconHelper.buildIconWidget(
                                iconStr,
                                size: 18,
                                color: accent,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    suffixIcon: Icon(Icons.expand_more_rounded, size: 20, color: secondaryText),
                  ).copyWith(
                    prefixIconConstraints: const BoxConstraints(minWidth: 36, minHeight: 24),
                  ),
                  child: Text(
                    srcAcc != null ? '${srcAcc.name} (${srcAcc.currencyCode})' : 'เลือกบัญชี',
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: primaryText,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],

            // 5. Date & Time Picker
            _buildDatePicker(theme),
            const SizedBox(height: 10),

            // 6. Income-specific Section: Accrued status, Work Period, Tax & WHT
            if (_transactionType == 'income') ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: _isCleared
                      ? VaultTheme.positive(context).withValues(alpha: isDark ? 0.14 : 0.08)
                      : accruedColor.withValues(alpha: isDark ? 0.16 : 0.11),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _isCleared
                        ? VaultTheme.positive(context).withValues(alpha: 0.35)
                        : accruedColor.withValues(alpha: 0.45),
                    width: 0.8,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      _isCleared ? Icons.check_circle_rounded : Icons.pending_actions_rounded,
                      size: 20,
                      color: _isCleared ? VaultTheme.positive(context) : accruedColor,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _isCleared ? 'สถานะ: ได้รับเงินแล้ว (Cleared)' : 'สถานะ: ค้างรับ (ยังไม่ได้รับเงินจริง)',
                            style: TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: _isCleared ? VaultTheme.positive(context) : accruedColor,
                            ),
                          ),
                          if (!_isCleared)
                            Text(
                              'เงินยังไม่เข้าบัญชีจริงจนกว่าจะกดรับเงิน',
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontSize: 11,
                                color: secondaryText,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (!_isCleared)
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: VaultTheme.positive(context),
                          foregroundColor: Colors.white,
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        ),
                        onPressed: () {
                          setState(() => _isCleared = true);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('เปลี่ยนสถานะเป็น "รับเงินแล้ว" (กดบันทึกการแก้ไขเพื่อยืนยัน)')),
                          );
                        },
                        icon: const Icon(Icons.check, size: 15),
                        label: const Text('รับแล้ว', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      )
                    else
                      TextButton(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          foregroundColor: secondaryText,
                        ),
                        onPressed: () => setState(() => _isCleared = false),
                        child: const Text('เปลี่ยนเป็นค้างรับ', style: TextStyle(fontSize: 11)),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              // Accrued Work Period Selector
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: VaultTheme.surfaceSubtle(context).withValues(alpha: isDark ? 0.35 : 0.45),
                  border: Border.all(color: border.withValues(alpha: 0.7), width: 0.8),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(Icons.calendar_month_outlined, size: 19, color: secondaryText),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'รอบเดือนของรายได้ (Work Period)',
                            style: TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              fontSize: 11,
                              color: secondaryText,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _workPeriod != null && _workPeriod!.trim().isNotEmpty
                                ? TransactionsDao.formatPeriodToTag(_workPeriod!)
                                : 'ไม่ได้ระบุรอบเดือน (นับตามวันทำรายการ)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: _workPeriod != null && _workPeriod!.trim().isNotEmpty
                                  ? accent
                                  : secondaryText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_workPeriod != null && _workPeriod!.trim().isNotEmpty) ...[
                      IconButton(
                        icon: Icon(Icons.close, size: 16, color: VaultTheme.negative(context)),
                        tooltip: 'ล้างรอบเดือน',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => setState(() => _workPeriod = null),
                      ),
                      IconButton(
                        icon: Icon(Icons.edit_calendar, size: 18, color: secondaryText),
                        tooltip: 'เปลี่ยนรอบเดือน',
                        visualDensity: VisualDensity.compact,
                        onPressed: _pickWorkPeriod,
                      ),
                    ] else
                      FilledButton.tonal(
                        style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
                        onPressed: _pickWorkPeriod,
                        child: const Text('ระบุรอบเดือน', style: TextStyle(fontSize: 12)),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              AppDropdownFormField<String>(
                isExpanded: true,
                dropdownColor: surface,
                style: TextStyle(fontFamily: VaultTheme.fontFamily, fontSize: 13, color: primaryText),
                decoration: AdaptiveFormModalShell.inputDecoration(
                  context,
                  labelText: 'ประเภทภาษีเงินได้บุคคลธรรมดา (ภ.ง.ด.)',
                ),
                initialValue: _selectedTaxCategory,
                items: const [
                  DropdownMenuItem(value: '40_1', child: Text('40(1) เงินเดือน / โบนัส', overflow: TextOverflow.ellipsis)),
                  DropdownMenuItem(value: '40_2', child: Text('40(2) ค่าจ้าง / ฟรีแลนซ์', overflow: TextOverflow.ellipsis)),
                  DropdownMenuItem(value: '40_4_interest', child: Text('40(4)(ก) ดอกเบี้ยเงินฝาก', overflow: TextOverflow.ellipsis)),
                  DropdownMenuItem(value: '40_4_dividend_th', child: Text('40(4)(ข) เงินปันผลหุ้นไทย', overflow: TextOverflow.ellipsis)),
                  DropdownMenuItem(value: '40_4_dividend_foreign', child: Text('40(4) เงินปันผลต่างประเทศ', overflow: TextOverflow.ellipsis)),
                  DropdownMenuItem(value: '40_4_crypto', child: Text('40(4) กำไรคริปโตเคอร์เรนซี', overflow: TextOverflow.ellipsis)),
                  DropdownMenuItem(value: '40_6_medical', child: Text('40(6) วิชาชีพแพทย์/การประกอบโรคศิลปะ', overflow: TextOverflow.ellipsis)),
                  DropdownMenuItem(value: '40_8', child: Text('40(8) ธุรกิจ / การพาณิชย์ / อื่นๆ', overflow: TextOverflow.ellipsis)),
                  DropdownMenuItem(value: 'non_taxable', child: Text('ไม่เข้าข่ายเสียภาษี (ยกเว้น)', overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (val) => setState(() => _selectedTaxCategory = val),
              ),
              const SizedBox(height: 10),
              TextFormField(
                key: const Key('edit_tx_wht_field'),
                controller: _whtController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                ],
                style: VaultTheme.tabular(fontSize: 13.5, color: primaryText),
                decoration: AdaptiveFormModalShell.inputDecoration(
                  context,
                  labelText: 'ภาษีหัก ณ ที่จ่าย (WHT)',
                  prefixText: '฿ ',
                ),
                onChanged: (_) => setState(() {}),
              ),
              Builder(
                builder: (ctx) {
                  final baseEval = AmountExpressionEvaluator.evaluate(_sourceAmountController.text.trim());
                  final whtEval = AmountExpressionEvaluator.evaluate(_whtController.text.trim());
                  final baseSatang = baseEval.isValid && (baseEval.satang ?? 0) > 0 ? baseEval.satang! : 0;
                  final currentWhtSatang = whtEval.isValid && (whtEval.satang ?? 0) > 0 ? whtEval.satang! : 0;
                  return WhtQuickRateChips(
                    baseSatang: baseSatang,
                    currentWhtSatang: currentWhtSatang,
                    onSelectRate: (_, computedSatang) {
                      _whtController.text = AmountExpressionEvaluator.formatSatangForInput(computedSatang);
                      setState(() {});
                    },
                  );
                },
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _tagController,
                style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 13.5),
                decoration: AdaptiveFormModalShell.inputDecoration(
                  context,
                  labelText: 'ป้ายกำกับ (Tag)',
                  hintText: 'เช่น เที่ยวญี่ปุ่น, เบิกได้',
                ),
              ),
            ] else if (_transactionType == 'expense') ...[
              TextFormField(
                controller: _tagController,
                style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 13.5),
                decoration: AdaptiveFormModalShell.inputDecoration(
                  context,
                  labelText: 'ป้ายกำกับ (Tag)',
                  hintText: 'เช่น เที่ยวญี่ปุ่น, เบิกได้',
                ),
              ),
            ] else ...[
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextFormField(
                      controller: _tagController,
                      style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 13.5),
                      decoration: AdaptiveFormModalShell.inputDecoration(
                        context,
                        labelText: 'ป้ายกำกับ (Tag)',
                        hintText: 'เช่น เที่ยวญี่ปุ่น, เบิกได้',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      controller: _feeController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                      ],
                      style: VaultTheme.tabular(fontSize: 13.5, color: primaryText),
                      decoration: AdaptiveFormModalShell.inputDecoration(
                        context,
                        labelText: 'ค่าธรรมเนียม',
                        prefixText: '฿ ',
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (!_isInvestmentTransaction && !isCrossCurrencyTransfer) ...[
              const SizedBox(height: 12),
              _buildRecurringSection(context),
            ],
          ],
        ),
      ),
      footer: AdaptiveFormFooter(
        cancelLabel: 'ยกเลิก',
        submitLabel: 'บันทึกการแก้ไข',
        onCancel: () => Navigator.of(context).pop(false),
        onSubmit: _submit,
      ),
    );
  }

  String _recurringFrequencyLabel(AppLocalizations l10n, String freq) {
    switch (freq.toLowerCase()) {
      case 'daily':
        return l10n.editTxRecurringFreqDaily;
      case 'weekly':
        return l10n.editTxRecurringFreqWeekly;
      case 'yearly':
        return l10n.editTxRecurringFreqYearly;
      case 'monthly':
      default:
        return l10n.editTxRecurringFreqMonthly;
    }
  }

  Widget _buildRecurringSection(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final isDark = VaultTheme.isDark(context);
    final accent = VaultTheme.accent(context);
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final border = VaultTheme.border(context);
    final surface = VaultTheme.surface(context);

    final linked = _linkedRule;
    if (linked != null) {
      return Container(
        key: const Key('edit_tx_recurring_linked_card'),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: accent.withValues(alpha: isDark ? 0.16 : 0.09),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: accent.withValues(alpha: 0.4), width: 0.8),
        ),
        child: Row(
          children: [
            Icon(Icons.repeat_rounded, size: 20, color: accent),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.editTxRecurringLinkedTitle,
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: primaryText,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${linked.title} • ${_recurringFrequencyLabel(l10n, linked.frequency)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 11.5,
                      color: secondaryText,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: accent,
                side: BorderSide(color: accent.withValues(alpha: 0.55)),
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: () async {
                final updated = await RecurringRuleDialog.show(context, rule: linked);
                if (updated == true && mounted) {
                  final refreshed = await ref.read(recurringTransactionsDaoProvider).getRuleById(linked.id);
                  if (mounted) {
                    setState(() => _linkedRule = refreshed);
                  }
                }
              },
              child: Text(
                l10n.editTxRecurringEditRule,
                style: TextStyle(
                  fontFamily: VaultTheme.fontFamily,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final previewNextRun = _enableRecurring
        ? RecurringEngine.computeFirstNextRunDateForExistingTransaction(
            frequency: _recurringFrequency,
            intervalUnits: 1,
            transactionDate: _transactionDate,
            referenceNow: DateTime.now(),
            dayOfMonth: _recurringFrequency == 'monthly'
                ? _recurringDayOfMonth
                : (_recurringFrequency == 'yearly' ? _transactionDate.day : null),
            dayOfWeek: _recurringFrequency == 'weekly' ? _recurringDayOfWeek : null,
          )
        : null;

    return Material(
      key: const Key('edit_tx_recurring_section'),
      color: surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: _enableRecurring ? accent.withValues(alpha: 0.55) : border.withValues(alpha: 0.75),
          width: _enableRecurring ? 1.0 : 0.8,
        ),
      ),
      child: Column(
        children: [
          CheckboxListTile(
            key: const Key('edit_tx_recurring_checkbox'),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12),
            dense: true,
            activeColor: accent,
            title: Text(
              l10n.editTxSetRecurringTitle,
              style: TextStyle(
                fontFamily: VaultTheme.fontFamily,
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: primaryText,
              ),
            ),
            subtitle: Text(
              l10n.editTxSetRecurringSubtitle,
              style: TextStyle(
                fontFamily: VaultTheme.fontFamily,
                fontSize: 11.5,
                color: secondaryText,
              ),
            ),
            value: _enableRecurring,
            onChanged: (val) => setState(() => _enableRecurring = val ?? false),
          ),
          if (_enableRecurring) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Divider(height: 1, color: border.withValues(alpha: 0.5)),
                  const SizedBox(height: 10),
                  AppDropdownFormField<String>(
                    isExpanded: true,
                    menuMaxHeight: 220,
                    dropdownColor: surface,
                    style: TextStyle(fontFamily: VaultTheme.fontFamily, fontSize: 12.5, color: primaryText),
                    decoration: AdaptiveFormModalShell.inputDecoration(
                      context,
                      labelText: l10n.editTxRecurringFrequency,
                    ),
                    initialValue: _recurringFrequency,
                    items: [
                      DropdownMenuItem(value: 'daily', child: Text(l10n.editTxRecurringFreqDaily)),
                      DropdownMenuItem(value: 'weekly', child: Text(l10n.editTxRecurringFreqWeekly)),
                      DropdownMenuItem(value: 'monthly', child: Text(l10n.editTxRecurringFreqMonthly)),
                      DropdownMenuItem(value: 'yearly', child: Text(l10n.editTxRecurringFreqYearly)),
                    ],
                    onChanged: (val) => setState(() => _recurringFrequency = val ?? 'monthly'),
                  ),
                  const SizedBox(height: 8),
                  if (_recurringFrequency == 'monthly')
                    AppDropdownFormField<int>(
                      isExpanded: true,
                      menuMaxHeight: 220,
                      dropdownColor: surface,
                      style: TextStyle(fontFamily: VaultTheme.fontFamily, fontSize: 12.5, color: primaryText),
                      decoration: AdaptiveFormModalShell.inputDecoration(
                        context,
                        labelText: l10n.editTxRecurringDayOfMonth,
                      ),
                      initialValue: _recurringDayOfMonth,
                      items: List.generate(31, (i) => i + 1)
                          .map((day) => DropdownMenuItem(
                                value: day,
                                child: Text(l10n.editTxRecurringDayOfMonthItem(day)),
                              ))
                          .toList(),
                      onChanged: (val) => setState(() => _recurringDayOfMonth = val ?? 1),
                    ),
                  if (_recurringFrequency == 'weekly')
                    AppDropdownFormField<int>(
                      isExpanded: true,
                      menuMaxHeight: 220,
                      dropdownColor: surface,
                      style: TextStyle(fontFamily: VaultTheme.fontFamily, fontSize: 12.5, color: primaryText),
                      decoration: AdaptiveFormModalShell.inputDecoration(
                        context,
                        labelText: l10n.editTxRecurringDayOfWeek,
                      ),
                      initialValue: _recurringDayOfWeek,
                      items: [
                        DropdownMenuItem(value: 1, child: Text(isThai ? 'วันจันทร์' : 'Monday')),
                        DropdownMenuItem(value: 2, child: Text(isThai ? 'วันอังคาร' : 'Tuesday')),
                        DropdownMenuItem(value: 3, child: Text(isThai ? 'วันพุธ' : 'Wednesday')),
                        DropdownMenuItem(value: 4, child: Text(isThai ? 'วันพฤหัสบดี' : 'Thursday')),
                        DropdownMenuItem(value: 5, child: Text(isThai ? 'วันศุกร์' : 'Friday')),
                        DropdownMenuItem(value: 6, child: Text(isThai ? 'วันเสาร์' : 'Saturday')),
                        DropdownMenuItem(value: 7, child: Text(isThai ? 'วันอาทิตย์' : 'Sunday')),
                      ],
                      onChanged: (val) => setState(() => _recurringDayOfWeek = val ?? 1),
                    ),
                  if (_transactionType == 'income') ...[
                    const SizedBox(height: 8),
                    AppDropdownFormField<String>(
                      isExpanded: true,
                      menuMaxHeight: 200,
                      dropdownColor: surface,
                      style: TextStyle(fontFamily: VaultTheme.fontFamily, fontSize: 12.5, color: primaryText),
                      decoration: AdaptiveFormModalShell.inputDecoration(
                        context,
                        labelText: isThai ? 'รอบเดือนทำงาน (Work Period)' : 'Work Period Reference',
                      ),
                      initialValue: _recurringWorkPeriodOffset,
                      items: [
                        DropdownMenuItem(
                          value: 'prev_month',
                          child: Text(
                            isThai ? 'เดือนก่อนหน้า (N - 1) เช่น ค่าเวร' : 'Previous Month (N - 1)',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        DropdownMenuItem(
                          value: 'same_month',
                          child: Text(
                            isThai ? 'เดือนเดียวกัน เช่น เงินเดือน' : 'Same Month (Current)',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                      onChanged: (val) {
                        if (val != null) setState(() => _recurringWorkPeriodOffset = val);
                      },
                    ),
                  ],
                  const SizedBox(height: 6),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    activeThumbColor: accent,
                    title: Text(
                      l10n.editTxRecurringAutoPostTitle,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 12.5,
                        color: primaryText,
                      ),
                    ),
                    subtitle: Text(
                      l10n.editTxRecurringAutoPostSubtitle,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 11,
                        color: secondaryText,
                      ),
                    ),
                    value: _recurringAutoPost,
                    onChanged: (val) => setState(() => _recurringAutoPost = val),
                  ),
                  if (previewNextRun != null)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: isDark ? 0.14 : 0.08),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.event_repeat_rounded, size: 15, color: accent),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              l10n.editTxRecurringNextRunPreview(
                                DateFormat('d MMM yyyy', isThai ? 'th' : 'en').format(previewNextRun),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: accent,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
