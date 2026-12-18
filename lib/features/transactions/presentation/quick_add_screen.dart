import 'dart:io';
import 'package:decimal/decimal.dart';
import 'package:drift/drift.dart' hide Column;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/daos/projects_dao.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/money/amount_expression_evaluator.dart';
import '../../../../core/money/money.dart';
import '../../../../core/services/widget_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_theme_style.dart';
import '../../../../core/theme/vault_theme.dart';
import '../../../../l10n/app_localizations.dart';
import '../../budget/data/special_project_mode_provider.dart';
import '../../slip_scanner/domain/slip_parse_result.dart';
import '../../slip_scanner/presentation/slip_scan_review_sheet.dart';
import '../../../../core/widgets/amount_expression_input_formatter.dart';
import '../../../../core/widgets/calculator_amount_bar.dart';
import '../../../../core/widgets/category_color_helper.dart';
import '../../../../core/widgets/category_icon_helper.dart';
import '../../../../core/widgets/project_icon_helper.dart';
import '../../../../core/widgets/special_project_flight_overlay.dart';
import '../../../../core/widgets/thousands_separator_input_formatter.dart';
import '../../categories/presentation/category_picker_sheet.dart';
import '../../insurance/presentation/insurance_policy_form_dialog.dart';
import '../../recurring/domain/recurring_engine.dart';
import '../../../../core/tax/income_tax_classifier.dart';
import '../../../../core/widgets/transaction_success_overlay.dart';
import 'package:intl/intl.dart';
import '../../../core/widgets/app_dropdown.dart';

class QuickAddScreen extends ConsumerStatefulWidget {
  final String? initialType;
  final bool isModal;
  final VoidCallback? onTransactionSaved;
  final String? initialCategoryId;
  final String? initialPolicyId;
  final int? initialAmountSatang;
  final String? initialNote;
  final DateTime? initialDate;
  final String? initialAccountId;
  final int? initialFeeSatang;
  final String? initialTag;

  const QuickAddScreen({
    super.key,
    this.initialType,
    this.isModal = false,
    this.onTransactionSaved,
    this.initialCategoryId,
    this.initialPolicyId,
    this.initialAmountSatang,
    this.initialNote,
    this.initialDate,
    this.initialAccountId,
    this.initialFeeSatang,
    this.initialTag,
  });

  @override
  ConsumerState<QuickAddScreen> createState() => _QuickAddScreenState();
}

class _QuickAddScreenState extends ConsumerState<QuickAddScreen>
    with SingleTickerProviderStateMixin {
  static const _uuid = Uuid();
  bool _isFlightAnimating = false;

  String _transactionType = 'expense'; // 'expense', 'income', 'transfer'
  String _amountString = '0';
  String? _selectedAccountId;
  String? _selectedDestinationAccountId;
  String? _selectedCategoryId;
  String? _selectedPolicyId;
  String? _selectedPolicyName;
  String _usdAmountString = '0'; // For cross-currency transfer
  String _note = '';
  String? _tag;
  int _feeThbSatang = 0;
  DateTime _transactionDate = DateTime.now();

  List<Account> _accounts = [];
  List<Category> _currentCategories = [];
  List<Project> _projects = [];

  // Accrued income & Tax classification options
  bool _isAccruedIncome = false;
  String _accruedWorkPeriod = '';
  String _selectedTaxCategory = '40_1';
  bool _userManuallyChangedTax = false;

  Account? get _currentSourceAccount =>
      _accounts.where((a) => a.id == _selectedAccountId).firstOrNull;
  Account? get _currentDestinationAccount =>
      _accounts.where((a) => a.id == _selectedDestinationAccountId).firstOrNull;

  // Additional options: Project and Recurring
  String? _selectedProjectId;
  ProjectStatus? _activeSpecialProjectStatus;
  bool _isRecurring = false;
  String _recurringFrequency = 'monthly';
  int _recurringDayOfMonth = 1;
  int _recurringDayOfWeek = 1;
  bool _recurringAutoPost = true;
  String _recurringWorkPeriodOffset = 'prev_month'; // 'prev_month' or 'same_month'
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();
  final TextEditingController _usdController = TextEditingController();
  bool _isCalculatorOpen = false;

  // Foreign Remittance tracking options
  int _remittanceTaxYearEarned = DateTime.now().year - 1;
  String _remittanceIncomeSourceType = 'capital_gain';

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    _usdController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    if (widget.initialDate != null) {
      _transactionDate = widget.initialDate!;
    }
    _accruedWorkPeriod =
        '${_transactionDate.year}-${_transactionDate.month.toString().padLeft(2, '0')}';
    if (widget.initialType != null) {
      _transactionType = widget.initialType!.toLowerCase();
    }
    if (widget.initialPolicyId != null) {
      _selectedPolicyId = widget.initialPolicyId;
      _tag = 'policy:${widget.initialPolicyId},deduction:life_insurance';
    }
    if (widget.initialAmountSatang != null && widget.initialAmountSatang! > 0) {
      final whole = widget.initialAmountSatang! ~/ 100;
      final frac = widget.initialAmountSatang! % 100;
      final raw = frac == 0
          ? '$whole'
          : '$whole.${frac.toString().padLeft(2, '0')}';
      _amountString = ThousandsSeparatorInputFormatter.formatRaw(raw);
      _amountController.text = _amountString;
    }
    if (widget.initialNote != null && widget.initialNote!.isNotEmpty) {
      _note = widget.initialNote!;
      _noteController.text = _note;
    }
    if (widget.initialFeeSatang != null && widget.initialFeeSatang! > 0) {
      _feeThbSatang = widget.initialFeeSatang!;
    }
    if (widget.initialTag != null && widget.initialTag!.trim().isNotEmpty) {
      _tag = (_tag == null || _tag!.isEmpty)
          ? widget.initialTag!.trim()
          : '$_tag,${widget.initialTag!.trim()}';
    }
    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    final accounts = await ref.read(accountsDaoProvider).getActiveAccounts();
    final categories = await ref.read(categoriesDaoProvider).getActiveCategories(_transactionType);
    final projects = await ref.read(projectsDaoProvider).getActiveProjects();
    final spNotifier = ref.read(specialProjectModeProvider.notifier);
    await spNotifier.validateAgainstActiveProjects(projects);
    final spState = ref.read(specialProjectModeProvider);

    ProjectStatus? activeProjectStatus;
    if (spState.isEnabled &&
        spState.activeProjectId != null &&
        widget.initialPolicyId == null &&
        projects.any((p) => p.id == spState.activeProjectId)) {
      activeProjectStatus =
          await ref.read(projectsDaoProvider).getProjectStatus(spState.activeProjectId!);
    }

    String? policyName;
    if (_selectedPolicyId != null) {
      final p = await ref.read(insuranceDaoProvider).getPolicyById(_selectedPolicyId!);
      policyName = p?.policyName;
    }

    if (mounted) {
      setState(() {
        _accounts = accounts;
        _currentCategories = categories;
        _projects = projects;
        _activeSpecialProjectStatus = activeProjectStatus;
        if (spState.isEnabled &&
            spState.activeProjectId != null &&
            widget.initialPolicyId == null &&
            projects.any((p) => p.id == spState.activeProjectId)) {
          _selectedProjectId = spState.activeProjectId;
        }
        if (policyName != null) {
          _selectedPolicyName = policyName;
        }
        if (accounts.isNotEmpty) {
          if (widget.initialAccountId != null &&
              accounts.any((a) => a.id == widget.initialAccountId)) {
            _selectedAccountId = widget.initialAccountId;
          } else {
            _selectedAccountId = accounts.first.id;
          }
          final others =
              accounts.where((a) => a.id != _selectedAccountId).toList();
          if (others.isNotEmpty) {
            _selectedDestinationAccountId = others.first.id;
          }
        }
        if (widget.initialCategoryId != null && categories.any((c) => c.id == widget.initialCategoryId)) {
          _selectedCategoryId = widget.initialCategoryId;
        } else if (categories.isNotEmpty) {
          _selectedCategoryId = categories.first.id;
        }
        _inferTaxCategory();
      });
    }
  }

  void _inferTaxCategory([String? newNote, String? newCatId]) {
    if (_transactionType != 'income') return;
    if (_userManuallyChangedTax && newCatId == null) return;
    final noteText = (newNote ?? _noteController.text).trim();
    final catId = newCatId ?? _selectedCategoryId;
    final cat = _currentCategories.where((c) => c.id == catId).firstOrNull;

    // 1. Explicit tax type on category if set
    if (cat?.taxIncomeType != null && cat!.taxIncomeType!.isNotEmpty) {
      _selectedTaxCategory = cat.taxIncomeType!;
      return;
    }

    // 2. Keyword rules for salary, doctor fees, shift, medical practice, non-taxable
    if (cat != null) {
      final name = '${cat.nameTh} ${cat.nameEn}'.toLowerCase();
      if (name.contains('salary') ||
          name.contains('เงินเดือน') ||
          name.contains('ค่าจ้าง') ||
          name.contains('พ.ต.ส.') ||
          name.contains('p4p') ||
          name.contains('รับจ้าง') ||
          name.contains('ค่าอยู่เวร') ||
          name.contains('เวร') ||
          name.contains('shift')) {
        _selectedTaxCategory = '40_1';
        return;
      }
      if (name.contains('df') ||
          name.contains('doctor fee') ||
          name.contains('ไม่ทำเวช') ||
          name.contains('เบี้ยเลี้ยง') ||
          name.contains('ค่าตอบแทน') ||
          name.contains('ot')) {
        _selectedTaxCategory = '40_2';
        return;
      }
      if (name.contains('ดอกเบี้ย') ||
          name.contains('ปันผล') ||
          name.contains('dividend') ||
          name.contains('interest')) {
        _selectedTaxCategory = '40_4';
        return;
      }
      if (name.contains('แพทย์') ||
          name.contains('วิชาชีพ') ||
          name.contains('คลินิก')) {
        _selectedTaxCategory = '40_6';
        return;
      }
      if (name.contains('รายรับอื่นๆ') ||
          name.contains('other income') ||
          name.contains('top up') ||
          name.contains('โอนเงิน') ||
          name.contains('ยกเว้น') ||
          name.contains('คืนเงิน')) {
        _selectedTaxCategory = 'non_taxable';
        return;
      }
    }

    final combined = '$noteText ${cat?.nameTh ?? ""} ${cat?.nameEn ?? ""}';
    final inferred = IncomeTaxClassifier.classify(
      name: combined,
      date: _transactionDate,
      amountSatang: 100000,
    );
    if (inferred.taxCategory == '40_1' ||
        inferred.taxCategory == '40_2' ||
        inferred.taxCategory == '40_6' ||
        inferred.taxCategory == '40_8' ||
        inferred.taxCategory == 'non_taxable') {
      _selectedTaxCategory = inferred.taxCategory;
    } else {
      _selectedTaxCategory = '40_1';
    }
  }

  String _formatWorkPeriodShort(String period, bool isThai) {
    final parts = period.split('-');
    if (parts.length == 2) {
      final year = int.tryParse(parts[0]);
      final month = int.tryParse(parts[1]);
      if (year != null && month != null && month >= 1 && month <= 12) {
        const thaiShortMonths = [
          'ม.ค.', 'ก.พ.', 'มี.ค.', 'เม.ย.', 'พ.ค.', 'มิ.ย.',
          'ก.ค.', 'ส.ค.', 'ก.ย.', 'ต.ค.', 'พ.ย.', 'ธ.ค.'
        ];
        const enShortMonths = [
          'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
          'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
        ];
        final shortYear = isThai ? (year + 543) % 100 : year % 100;
        return isThai
            ? '${thaiShortMonths[month - 1]} $shortYear'
            : '${enShortMonths[month - 1]} \'$shortYear';
      }
    }
    return period;
  }


  Future<void> _scanSlipFromPicker() async {
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.image,
        withData: true,
      );
      if (picked == null || picked.files.isEmpty || !mounted) return;

      final file = picked.files.single;
      var bytes = file.bytes;
      if ((bytes == null || bytes.isEmpty) && !kIsWeb && file.path != null) {
        bytes = await File(file.path!).readAsBytes();
      }
      if (bytes == null || bytes.isEmpty || !mounted) return;

      final ext = (file.extension ?? '').toLowerCase();
      final mime = ext == 'png'
          ? 'image/png'
          : (ext == 'webp' ? 'image/webp' : 'image/jpeg');

      final parsed = await SlipScanReviewSheet.show(
        context,
        imageBytes: bytes,
        mimeType: mime,
      );
      if (parsed == null || !mounted) return;

      await _applySlipResult(parsed);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('ไม่สามารถเปิดรูปสลิปได้: $e')),
      );
    }
  }

  Future<void> _applySlipResult(SlipParseResult parsed) async {
    final targetType = parsed.transactionType;
    final cats = await ref
        .read(categoriesDaoProvider)
        .getActiveCategories(targetType);
    if (!mounted) return;

    final formattedAmount =
        AmountExpressionEvaluator.formatSatangForInput(parsed.amountSatang);
    final suggestedNote = SlipParseResult.buildSuggestedNote(parsed);
    final slipRefTag = SlipParseResult.buildSlipRefTag(parsed.transRef);

    setState(() {
      _transactionType = targetType;
      _currentCategories = cats;
      _amountString = formattedAmount;
      _amountController.value = TextEditingValue(
        text: formattedAmount,
        selection: TextSelection.collapsed(offset: formattedAmount.length),
      );
      if (parsed.transactionDate != null) {
        _transactionDate = parsed.transactionDate!;
      }
      if (parsed.matchedAccountId != null &&
          _accounts.any((a) => a.id == parsed.matchedAccountId)) {
        _selectedAccountId = parsed.matchedAccountId;
      }
      if (parsed.suggestedCategoryId != null &&
          cats.any((c) => c.id == parsed.suggestedCategoryId)) {
        _selectedCategoryId = parsed.suggestedCategoryId;
      } else if (cats.isNotEmpty) {
        _selectedCategoryId = cats.first.id;
      }
      if (suggestedNote.isNotEmpty) {
        _note = suggestedNote;
        _noteController.text = suggestedNote;
      }
      if (parsed.feeSatang > 0) {
        _feeThbSatang = parsed.feeSatang;
      }
      if (slipRefTag != null) {
        if (_tag == null || _tag!.isEmpty) {
          _tag = slipRefTag;
        } else if (!_tag!.contains(slipRefTag)) {
          _tag = '$_tag,$slipRefTag';
        }
      }
      _inferTaxCategory();
    });
  }

  Future<void> _showHistorySheet() async {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final sinceDate = DateTime.now().subtract(const Duration(days: 30));
    final historyList = await ref.read(transactionsDaoProvider).getRecentTransactionsByType(
      transactionType: _transactionType,
      sinceDate: sinceDate,
      limit: 50,
    );
    final allCats = await ref.read(categoriesDaoProvider).getAllCategories();
    final catMap = {for (final c in allCats) c.id: c};

    if (!mounted) return;

    String typeTitle;
    if (_transactionType == 'expense') {
      typeTitle = isThai ? 'ประวัติรายจ่าย (30 วัน)' : 'Expense History (30 Days)';
    } else if (_transactionType == 'income') {
      typeTitle = isThai ? 'ประวัติรายรับ (30 วัน)' : 'Income History (30 Days)';
    } else {
      typeTitle = isThai ? 'ประวัติโอนเงิน (30 วัน)' : 'Transfer History (30 Days)';
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        String searchQuery = '';
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final filtered = historyList.where((tx) {
              if (searchQuery.trim().isEmpty) return true;
              final q = searchQuery.toLowerCase();
              final note = (tx.note ?? '').toLowerCase();
              final cat = tx.categoryId != null ? catMap[tx.categoryId] : null;
              final catName = '${cat?.nameTh ?? ''} ${cat?.nameEn ?? ''}'.toLowerCase();
              return note.contains(q) || catName.contains(q);
            }).toList();

            return DraggableScrollableSheet(
              initialChildSize: 0.65,
              minChildSize: 0.4,
              maxChildSize: 0.9,
              expand: false,
              builder: (ctx, scrollController) {
                return SafeArea(
                  child: Column(
                    children: [
                      Container(
                        width: 36,
                        height: 4,
                        margin: const EdgeInsets.only(top: 10, bottom: 8),
                        decoration: BoxDecoration(
                          color: VaultTheme.border(ctx),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                        child: Row(
                          children: [
                            Icon(Icons.history_rounded, color: VaultTheme.accent(ctx), size: 22),
                            const SizedBox(width: 8),
                            Text(
                              typeTitle,
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                            ),
                            const Spacer(),
                            IconButton(
                              icon: const Icon(Icons.close, size: 20),
                              onPressed: () => Navigator.pop(ctx),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                        child: TextField(
                          decoration: InputDecoration(
                            hintText: isThai ? 'ค้นหาชื่อรายการ/หมวดหมู่...' : 'Search note or category...',
                            prefixIcon: const Icon(Icons.search, size: 20),
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          onChanged: (val) => setSheetState(() => searchQuery = val),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Expanded(
                        child: filtered.isEmpty
                            ? Center(
                                child: Text(
                                  isThai ? 'ไม่พบประวัติรายการในช่วง 30 วันที่ผ่านมา' : 'No history found in the last 30 days',
                                  style: TextStyle(color: VaultTheme.secondaryText(ctx)),
                                ),
                              )
                            : ListView.separated(
                                controller: scrollController,
                                itemCount: filtered.length,
                                separatorBuilder: (context, index) => Divider(
                                  height: 1,
                                  thickness: 0.6,
                                  color: VaultTheme.border(ctx).withValues(alpha: 0.55),
                                ),
                                itemBuilder: (ctx, i) {
                                  final tx = filtered[i];
                                  final cat = tx.categoryId != null ? catMap[tx.categoryId] : null;
                                  final catName = cat != null
                                      ? (isThai ? cat.nameTh : cat.nameEn)
                                      : (isThai ? 'ไม่ระบุหมวดหมู่' : 'Uncategorized');
                                  final displayName = tx.note?.isNotEmpty == true ? tx.note! : catName;
                                  final dateStr = DateFormat('d/M/yyyy').format(tx.transactionDate);
                                  final amountStr = Money(tx.amountOriginalSatang).format(symbol: '฿');
                                  final itemColor = _transactionType == 'expense'
                                      ? VaultTheme.negative(ctx)
                                      : (_transactionType == 'income'
                                          ? VaultTheme.positive(ctx)
                                          : VaultTheme.accent(ctx));

                                  return ListTile(
                                    leading: CircleAvatar(
                                      radius: 18,
                                      backgroundColor: itemColor.withValues(alpha: 0.14),
                                      child: Icon(
                                        _transactionType == 'expense'
                                            ? Icons.arrow_upward_rounded
                                            : _transactionType == 'income'
                                                ? Icons.arrow_downward_rounded
                                                : Icons.swap_horiz,
                                        size: 18,
                                        color: itemColor,
                                      ),
                                    ),
                                    title: Text(
                                      displayName,
                                      style: TextStyle(
                                        fontFamily: VaultTheme.fontFamily,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 14,
                                        color: VaultTheme.primaryText(ctx),
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    subtitle: Text(
                                      '$catName • $dateStr',
                                      style: TextStyle(fontSize: 12, color: VaultTheme.secondaryText(ctx)),
                                    ),
                                    trailing: Text(
                                      amountStr,
                                      style: VaultTheme.tabular(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                        color: itemColor,
                                      ),
                                    ),
                                    onTap: () {
                                      Navigator.pop(ctx);
                                      _applyTransactionFromHistory(tx);
                                    },
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  void _applyTransactionFromHistory(Transaction tx) {
    setState(() {
      final whole = tx.amountOriginalSatang ~/ 100;
      final frac = tx.amountOriginalSatang % 100;
      final raw = frac == 0
          ? '$whole'
          : '$whole.${frac.toString().padLeft(2, '0')}';
      _amountString = ThousandsSeparatorInputFormatter.formatRaw(raw);
      _amountController.text = _amountString;
      _selectedAccountId = tx.sourceAccountId;
      _selectedDestinationAccountId = tx.destinationAccountId;
      _selectedCategoryId = tx.categoryId;
      if (tx.taxCategory != null) {
        _selectedTaxCategory = tx.taxCategory!;
      }
      _note = tx.note ?? '';
      _noteController.text = _note;
      _tag = tx.tag;
      _feeThbSatang = tx.feeThbSatang;
      _transactionDate = DateTime.now();
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('ดึงข้อมูลจากประวัติเรียบร้อยแล้ว')),
    );
  }

  void _applyCalculatorIfNeeded() {
    if (!AmountExpressionEvaluator.hasOperator(_amountController.text)) return;
    final next = AmountExpressionEvaluator.applyEquals(_amountController.text);
    if (next != _amountController.text) {
      setState(() {
        _amountController.value = TextEditingValue(
          text: next,
          selection: TextSelection.collapsed(offset: next.length),
        );
        _amountString = next;
      });
    }
  }

  Future<void> _submitTransaction() async {
    final l10n = AppLocalizations.of(context);
    final rawAmountText = _amountController.text.trim();
    final effectiveAmountStr =
        (rawAmountText.isNotEmpty ? rawAmountText : _amountString).trim();
    final evalResult = AmountExpressionEvaluator.evaluate(effectiveAmountStr);
    if (evalResult.isDivisionByZero) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n?.calculatorDivByZeroError ?? 'หารด้วย 0 ไม่ได้'),
        ),
      );
      return;
    }
    if (!evalResult.isValid ||
        evalResult.satang == null ||
        evalResult.decimalValue == null ||
        evalResult.satang! <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('กรุณาระบุจำนวนเงินที่มากกว่า 0')),
      );
      return;
    }

    if (AmountExpressionEvaluator.hasOperator(effectiveAmountStr) &&
        evalResult.formattedAmount != null) {
      _amountController.value = TextEditingValue(
        text: evalResult.formattedAmount!,
        selection: TextSelection.collapsed(
          offset: evalResult.formattedAmount!.length,
        ),
      );
      _amountString = evalResult.formattedAmount!;
    }

    final parsedDecimal = evalResult.decimalValue!;

    if (_selectedAccountId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('กรุณาเลือกบัญชี')),
      );
      return;
    }

    final amountSatang = evalResult.satang!;
    final now = DateTime.now();

    final sourceAccount = await ref.read(accountsDaoProvider).getAccountById(_selectedAccountId!);
    if (sourceAccount == null) return;

    String currencyCode = sourceAccount.currencyCode;
    int amountOriginalSatang = amountSatang;
    int amountThbSatang = amountSatang;
    String fxRate = '1.000000';

    // Transfer logic
    if (_transactionType == 'transfer' && _selectedDestinationAccountId != null) {
      final destAccount = await ref.read(accountsDaoProvider).getAccountById(_selectedDestinationAccountId!);
      if (destAccount != null) {
        final srcCurrency = sourceAccount.currencyCode;
        final dstCurrency = destAccount.currencyCode;

        if (srcCurrency != dstCurrency) {
          final rawDest = (_usdController.text.trim().isNotEmpty
                  ? _usdController.text
                  : _usdAmountString)
              .replaceAll(',', '')
              .trim();
          final secondaryMoney = Money.tryParse(rawDest);
          final secondaryDecimal = Decimal.tryParse(rawDest);
          if (secondaryMoney == null ||
              secondaryDecimal == null ||
              secondaryMoney.inSatang <= 0) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('กรุณาระบุจำนวนเงินปลายทาง ($dstCurrency)')),
              );
            }
            return;
          }

          if (srcCurrency == 'THB' && dstCurrency == 'USD') {
            // THB -> USD: parsedDecimal is THB, secondaryDecimal is USD
            currencyCode = 'USD';
            amountOriginalSatang = secondaryMoney.inSatang; // USD cents
            amountThbSatang = amountSatang; // THB satang
            final calculatedRate =
                (parsedDecimal / secondaryDecimal).toDecimal(scaleOnInfinitePrecision: 6);
            fxRate = calculatedRate.toStringAsFixed(6);
          } else if (srcCurrency == 'USD' && dstCurrency == 'THB') {
            // USD -> THB: parsedDecimal is USD, secondaryDecimal is THB (bringing money back to Thailand)
            currencyCode = 'USD';
            amountOriginalSatang = amountSatang; // USD cents
            amountThbSatang = secondaryMoney.inSatang; // THB satang
            final calculatedRate =
                (secondaryDecimal / parsedDecimal).toDecimal(scaleOnInfinitePrecision: 6);
            fxRate = calculatedRate.toStringAsFixed(6);
          } else {
            // Generic foreign currency exchange
            currencyCode = dstCurrency != 'THB' ? dstCurrency : srcCurrency;
            amountOriginalSatang = secondaryMoney.inSatang;
            amountThbSatang = amountSatang;
            final calculatedRate =
                (parsedDecimal / secondaryDecimal).toDecimal(scaleOnInfinitePrecision: 6);
            fxRate = calculatedRate.toStringAsFixed(6);
          }
        } else if (srcCurrency == 'USD' && dstCurrency == 'USD') {
          // USD -> USD transfer
          currencyCode = 'USD';
          amountOriginalSatang = amountSatang;
          final latestRate = await ref.read(accountsDaoProvider).getLatestUsdFxRate();
          amountThbSatang = (Decimal.fromInt(amountSatang) * latestRate).round().toBigInt().toInt();
          fxRate = latestRate.toString();
        }
      }
    } else if (_transactionType != 'transfer' && sourceAccount.currencyCode == 'USD') {
      // Expense or income directly from a USD account
      currencyCode = 'USD';
      amountOriginalSatang = amountSatang;
      final latestRate = await ref.read(accountsDaoProvider).getLatestUsdFxRate();
      amountThbSatang = (Decimal.fromInt(amountSatang) * latestRate).round().toBigInt().toInt();
      fxRate = latestRate.toString();
    }

    _note = _noteController.text.trim();

    // Effective tag with optional project association & auto-deduction tags
    String? effectiveTag = _tag;
    if (_selectedProjectId != null) {
      final pTag = 'project:$_selectedProjectId';
      effectiveTag = (effectiveTag != null && effectiveTag.isNotEmpty) ? '$effectiveTag,$pTag' : pTag;
    }

    if (_transactionType == 'expense') {
      final cat = _selectedCategoryId != null
          ? _currentCategories.where((c) => c.id == _selectedCategoryId).firstOrNull
          : null;
      final catName = '${cat?.nameTh ?? ""} ${cat?.nameEn ?? ""}'.toLowerCase();
      final noteLower = _note.toLowerCase();

      final tagsList = <String>[];
      if (effectiveTag != null && effectiveTag.isNotEmpty) {
        tagsList.addAll(effectiveTag.split(',').map((t) => t.trim()));
      }

      if (catName.contains('กบข') || catName.contains('gpf') || noteLower.contains('กบข') || noteLower.contains('gpf')) {
        if (!tagsList.any((t) => t.contains('deduction:gpf'))) {
          tagsList.add('deduction:gpf');
        }
      }

      if (_selectedPolicyId != null) {
        tagsList.removeWhere((t) => t.startsWith('policy:'));
        tagsList.add('policy:$_selectedPolicyId');
        if (!tagsList.contains('deduction:life_insurance')) {
          tagsList.add('deduction:life_insurance');
        }
      } else if (noteLower.contains('ประกัน') || catName.contains('ประกัน')) {
        if (!tagsList.any((t) => t.contains('deduction:life_insurance'))) {
          tagsList.add('deduction:life_insurance');
        }
      }

      effectiveTag = tagsList.isNotEmpty ? tagsList.join(',') : null;
    }

    String? taxCat;
    int whtSatang = 0;
    if (_transactionType == 'income') {
      taxCat = _selectedTaxCategory;
      if (taxCat == 'non_taxable') {
        whtSatang = 0;
      } else if (taxCat == '40_1') {
        final cat = _selectedCategoryId != null
            ? _currentCategories.where((c) => c.id == _selectedCategoryId).firstOrNull
            : null;
        final catName = '${cat?.nameTh ?? ""} ${cat?.nameEn ?? ""}'.toLowerCase();
        final noteLower = _note.toLowerCase();
        final isJuly2026OrLater = _transactionDate.year > 2026 ||
            (_transactionDate.year == 2026 && _transactionDate.month >= 7);

        if ((catName.contains('p4p') || catName.contains('พ.ต.ส.') || catName.contains('พตส') ||
             noteLower.contains('p4p') || noteLower.contains('พ.ต.ส.') || noteLower.contains('พตส')) &&
            isJuly2026OrLater) {
          whtSatang = (amountThbSatang * 5) ~/ 100;
        }
      }
    }

    final isAccrued = _transactionType == 'income' && _isAccruedIncome;

    final newTx = TransactionsCompanion.insert(
      id: _uuid.v4(),
      transactionType: _transactionType,
      sourceAccountId: Value(isAccrued ? null : _selectedAccountId),
      destinationAccountId: _transactionType == 'transfer' ? Value(_selectedDestinationAccountId) : const Value(null),
      categoryId: _transactionType != 'transfer' ? Value(_selectedCategoryId) : const Value(null),
      amountOriginalSatang: amountOriginalSatang,
      currencyCode: currencyCode,
      fxRate: Value(fxRate),
      amountThbSatang: amountThbSatang,
      feeThbSatang: Value(_feeThbSatang),
      taxCategory: Value(taxCat),
      withholdingTaxSatang: Value(whtSatang),
      tag: Value(effectiveTag),
      transactionDate: _transactionDate,
      workPeriod: Value(isAccrued ? _accruedWorkPeriod : null),
      expectedAmountSatang: Value(isAccrued ? amountThbSatang : null),
      isCleared: Value(!isAccrued),
      note: Value(_note.isEmpty ? null : _note),
      createdAt: now,
      updatedAt: now,
    );

    await ref.read(transactionsDaoProvider).insertTransaction(newTx);

    // If this is an offshore -> domestic transfer, sync remittance with custom options
    if (_transactionType == 'transfer') {
      final insertedTx = await ref.read(transactionsDaoProvider).getTransactionById(newTx.id.value);
      if (insertedTx != null) {
        await ref.read(remittancesDaoProvider).syncFromTransferTransaction(
          insertedTx,
          taxYearEarned: _remittanceTaxYearEarned,
          incomeSourceType: _remittanceIncomeSourceType,
        );
      }
    }

    // If recurring is checked, create recurring rule
    if (_isRecurring) {
      final nextRunDate = RecurringEngine.computeNextRunDate(
        frequency: _recurringFrequency,
        intervalUnits: 1,
        dayOfMonth: _recurringDayOfMonth,
        fromDate: _transactionDate,
      );

      final title = _note.isNotEmpty
          ? _note
          : 'รายการ${_formatType(_transactionType)}ประจำ (${Money(amountThbSatang).format(symbol: '฿')})';

      String? ruleNote = _note.isNotEmpty ? _note : null;
      if (_transactionType == 'income') {
        final metaTags = [
          '[work_period:$_recurringWorkPeriodOffset]',
          '[tax_cat:$_selectedTaxCategory]',
          if (_isAccruedIncome) '[accrued]',
        ].join(' ');
        ruleNote = ruleNote != null ? '$ruleNote $metaTags' : metaTags;
      }

      await ref.read(recurringTransactionsDaoProvider).createRule(
        RecurringRulesCompanion.insert(
          id: _uuid.v4(),
          title: title,
          transactionType: _transactionType,
          sourceAccountId: _selectedAccountId!,
          destinationAccountId: _transactionType == 'transfer' ? Value(_selectedDestinationAccountId) : const Value(null),
          categoryId: _transactionType != 'transfer' ? Value(_selectedCategoryId) : const Value(null),
          amountSatang: amountSatang,
          currencyCode: currencyCode,
          frequency: _recurringFrequency,
          intervalUnits: const Value(1),
          dayOfMonth: Value(_recurringFrequency == 'monthly' ? _recurringDayOfMonth : null),
          nextRunDate: nextRunDate,
          autoPost: Value(_recurringAutoPost),
          isActive: const Value(true),
          note: Value(ruleNote),
          createdAt: now,
          updatedAt: now,
        ),
      );
    }

    // Update Widget
    _updateWidget();

    // Notify listeners across app of transaction change
    ref.read(transactionsVersionProvider.notifier).state++;

    if (mounted) {
      // Show success animation overlay
      TransactionSuccessOverlay.show(context);

      widget.onTransactionSaved?.call();
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop(true);
      } else {
        // Reset amount and additional options
        final spState = ref.read(specialProjectModeProvider);
        final keepProjectId = (spState.isEnabled &&
                spState.activeProjectId != null &&
                widget.initialPolicyId == null &&
                _projects.any((p) => p.id == spState.activeProjectId))
            ? spState.activeProjectId
            : null;
        setState(() {
          _amountString = '0';
          _amountController.clear();
          _usdAmountString = '0';
          _usdController.clear();
          _note = '';
          _noteController.clear();
          _tag = null;
          _feeThbSatang = 0;
          _selectedProjectId = keepProjectId;
          _isRecurring = false;
          _isAccruedIncome = false;
          _recurringWorkPeriodOffset = 'prev_month';
          _userManuallyChangedTax = false;
        });
        if (keepProjectId != null) {
          ref.read(projectsDaoProvider).getProjectStatus(keepProjectId).then((status) {
            if (mounted) {
              setState(() => _activeSpecialProjectStatus = status);
            }
          });
        }
      }
    }
  }

  Future<void> _handleAirplaneToggle() async {
    if (_isFlightAnimating || _projects.isEmpty) return;
    final currentlyEnabled = ref.read(specialProjectModeProvider).isEnabled;
    setState(() => _isFlightAnimating = true);
    try {
      await playSpecialProjectFlightTransition(
        context,
        vsync: this,
        entering: !currentlyEnabled,
        onMidpoint: () {
          _toggleSpecialProjectMode(!currentlyEnabled);
        },
      );
    } finally {
      if (mounted) {
        setState(() => _isFlightAnimating = false);
      }
    }
  }

  Future<void> _showProjectPickerSheet(
    BuildContext context,
    bool isThai,
    String activeProjectId,
    Color projectAccent,
  ) async {
    final l10n = AppLocalizations.of(context);
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      backgroundColor: VaultTheme.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: VaultTheme.border(ctx),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                Icon(Icons.flight_rounded, color: projectAccent, size: 20),
                const SizedBox(width: 8),
                Text(
                  l10n?.specialProjectModeSwitchProject ??
                      (isThai ? 'เลือกโครงการพิเศษ' : 'Select Special Project'),
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: VaultTheme.primaryText(ctx),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: _projects.length,
                separatorBuilder: (_, _) => Divider(
                  height: 1,
                  thickness: 0.6,
                  color: VaultTheme.border(ctx),
                ),
                itemBuilder: (_, index) {
                  final p = _projects[index];
                  final selected = p.id == activeProjectId;
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                    leading: Icon(
                      ProjectIconHelper.getIcon(p.icon),
                      color: selected ? projectAccent : VaultTheme.secondaryText(ctx),
                    ),
                    title: Text(
                      p.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                        color: VaultTheme.primaryText(ctx),
                      ),
                    ),
                    subtitle: selected && _activeSpecialProjectStatus != null
                        ? Text(
                            _activeSpecialProjectStatus!.remainingSatang >= 0
                                ? '${isThai ? 'เหลือ' : 'Left'} ${Money(_activeSpecialProjectStatus!.remainingSatang).format(symbol: '฿')} / ${Money(p.targetBudgetSatang).format(symbol: '฿')}'
                                : '${isThai ? 'เกินงบ' : 'Over'} ${Money(_activeSpecialProjectStatus!.remainingSatang.abs()).format(symbol: '฿')}',
                            style: VaultTheme.tabular(
                              fontSize: 11.5,
                              color: _activeSpecialProjectStatus!.remainingSatang >= 0
                                  ? VaultTheme.secondaryText(ctx)
                                  : VaultTheme.negative(ctx),
                            ),
                          )
                        : (p.targetBudgetSatang > 0
                            ? Text(
                                '${isThai ? 'งบโครงการ' : 'Budget'} ${Money(p.targetBudgetSatang).format(symbol: '฿')}',
                                style: VaultTheme.tabular(
                                  fontSize: 11.5,
                                  color: VaultTheme.secondaryText(ctx),
                                ),
                              )
                            : null),
                    trailing: selected
                        ? Icon(Icons.check_circle_rounded, color: projectAccent)
                        : null,
                    onTap: () {
                      Navigator.of(ctx).pop();
                      if (!selected) {
                        _toggleSpecialProjectMode(true, projectId: p.id);
                      }
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Divider(height: 1, thickness: 0.7, color: VaultTheme.border(ctx)),
            const SizedBox(height: 6),
            TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: VaultTheme.negative(ctx),
                padding: const EdgeInsets.symmetric(vertical: 10),
              ),
              icon: const Icon(Icons.flight_land_rounded, size: 18),
              label: Text(
                l10n?.specialProjectModeOffAction ??
                    (isThai ? 'ปิดโหมดโครงการพิเศษ' : 'Exit Special Project Mode'),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              onPressed: () {
                Navigator.of(ctx).pop();
                _handleAirplaneToggle();
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _toggleSpecialProjectMode(bool enable, {String? projectId}) async {
    final notifier = ref.read(specialProjectModeProvider.notifier);
    if (enable) {
      final targetId = projectId ?? _selectedProjectId ?? _projects.firstOrNull?.id;
      if (targetId == null) return;
      await notifier.enable(targetId);
      final status = await ref.read(projectsDaoProvider).getProjectStatus(targetId);
      if (mounted) {
        setState(() {
          _selectedProjectId = targetId;
          _activeSpecialProjectStatus = status;
        });
      }
    } else {
      await notifier.disable();
      if (mounted) {
        setState(() {
          _selectedProjectId = null;
          _activeSpecialProjectStatus = null;
        });
      }
    }
  }

  Future<void> _updateWidget() async {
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
  }

  String _formatType(String type, [bool isThai = true]) {
    switch (type) {
      case 'expense':
        return isThai ? 'รายจ่าย' : 'Expense';
      case 'income':
        return isThai ? 'รายรับ' : 'Income';
      case 'transfer':
        return isThai ? 'โอนเงิน' : 'Transfer';
      default:
        return type;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final l10n = AppLocalizations.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final spState = ref.watch(specialProjectModeProvider);
    final Project? activeModeProject = (spState.isEnabled &&
            spState.activeProjectId != null &&
            widget.initialPolicyId == null)
        ? _projects.where((p) => p.id == spState.activeProjectId).firstOrNull
        : null;
    final bool isProjectMode = activeModeProject != null;

    final projectAccent = isDark ? const Color(0xFF7DD3FC) : const Color(0xFF0284C7);
    const projectButtonBg = Color(0xFF0284C7);

    final transferBlue = VaultTheme.transferColor(context);
    final amountBgColor = isProjectMode
        ? (isDark
            ? const Color(0xFF102A43).withValues(alpha: 0.90)
            : Colors.white.withValues(alpha: 0.94))
        : (isDark
            ? (_transactionType == 'transfer' ? const Color(0xFF0F2537) : const Color(0xFF1E293B))
            : (_transactionType == 'expense'
                ? const Color(0xFFFEF2F2)
                : (_transactionType == 'income' ? const Color(0xFFECFDF5) : const Color(0xFFEFF6FF))));
    final amountBorderColor = isProjectMode
        ? (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0EA5E9))
        : (isDark
            ? (_transactionType == 'transfer' ? const Color(0xFF2B4C7E) : const Color(0xFF334155))
            : (_transactionType == 'expense'
                ? const Color(0xFFFECACA)
                : (_transactionType == 'income' ? const Color(0xFFA7F3D0) : const Color(0xFF93C5FD))));
    final amountTextColor = _transactionType == 'expense'
        ? AppTheme.expenseColor(context)
        : (_transactionType == 'income' ? AppTheme.incomeColor(context) : AppTheme.transferColor(context));

    final srcAcc = _currentSourceAccount;
    final srcCurrency = srcAcc?.currencyCode ?? 'THB';
    final srcSymbol = srcCurrency == 'USD' ? '\$ ' : (srcCurrency == 'THB' ? '฿ ' : '$srcCurrency ');
    final amountTextLen = _amountController.text.length;
    final double dynamicAmountFontSize = amountTextLen > 16
        ? 20.0
        : (amountTextLen > 13 ? 23.0 : (amountTextLen > 10 ? 27.0 : 32.0));
    final bool canUseProjectMode = _projects.isNotEmpty && widget.initialPolicyId == null;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: isProjectMode
            ? (isDark ? const Color(0xFF0E2A47) : const Color(0xFFD6EEFF))
            : null,
        foregroundColor: isProjectMode
            ? (isDark ? Colors.white : const Color(0xFF0C4A6E))
            : null,
        leading: widget.isModal
            ? IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).pop(),
              )
            : null,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n?.quickAddKeypad ?? (isThai ? 'บันทึกด่วน' : 'Quick Add'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 280),
              transitionBuilder: (child, anim) => FadeTransition(
                opacity: anim,
                child: SizeTransition(
                  sizeFactor: anim,
                  alignment: Alignment.topCenter,
                  child: child,
                ),
              ),
              child: isProjectMode
                  ? InkWell(
                      key: const Key('quick_add_project_picker_pill'),
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => _showProjectPickerSheet(
                        context,
                        isThai,
                        activeModeProject.id,
                        projectAccent,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.only(top: 1, bottom: 2, right: 4),
                        child: Row(
                          mainAxisSize: MainAxisSize.max,
                          children: [
                            Icon(
                              ProjectIconHelper.getIcon(activeModeProject.icon),
                              size: 13.5,
                              color: projectAccent,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                activeModeProject.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: projectAccent,
                                ),
                              ),
                            ),
                            const SizedBox(width: 2),
                            Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: projectAccent),
                          ],
                        ),
                      ),
                    )
                  : const SizedBox.shrink(key: ValueKey('normal_mode_subtitle')),
            ),
          ],
        ),
        actions: [
          IconButton(
            key: const Key('quick_add_scan_slip_btn'),
            icon: const Icon(Icons.document_scanner_outlined, size: 21),
            tooltip: l10n?.slipScannerButtonLabel ?? (isThai ? 'สแกนสลิป' : 'Scan Slip'),
            onPressed: _scanSlipFromPicker,
          ),
          TextButton.icon(
            icon: const Icon(Icons.history_rounded, size: 18),
            label: Text(isThai ? 'ประวัติ' : 'History'),
            onPressed: _showHistorySheet,
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: SkyCloudsBackground(
                  key: const Key('quick_add_sky_clouds_bg'),
                  isVisible: isProjectMode,
                ),
              ),
            ),
            SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(16, 12, 16, canUseProjectMode ? 84 : 16),
              child: Column(
                children: [
            // 1. Transaction Type Segmented Buttons
            SizedBox(
              height: 38,
              width: double.infinity,
              child: SegmentedButton<String>(
                style: SegmentedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  selectedBackgroundColor: !isProjectMode && _transactionType == 'transfer'
                      ? transferBlue.withValues(alpha: isDark ? 0.24 : 0.14)
                      : null,
                  selectedForegroundColor: !isProjectMode && _transactionType == 'transfer'
                      ? transferBlue
                      : null,
                ),
                segments: [
                  ButtonSegment(value: 'expense', label: Text(l10n?.expense ?? (isThai ? 'รายจ่าย' : 'Expense'), style: const TextStyle(fontSize: 13)), icon: const Icon(Icons.remove_circle_outline, size: 16)),
                  ButtonSegment(value: 'income', label: Text(l10n?.income ?? (isThai ? 'รายรับ' : 'Income'), style: const TextStyle(fontSize: 13)), icon: const Icon(Icons.add_circle_outline, size: 16)),
                  ButtonSegment(value: 'transfer', label: Text(l10n?.transfer ?? (isThai ? 'โอนเงิน' : 'Transfer'), style: const TextStyle(fontSize: 13)), icon: const Icon(Icons.swap_horiz, size: 16)),
                ],
                selected: {_transactionType},
                onSelectionChanged: (newVal) async {
                  final newType = newVal.first;
                  final cats = await ref.read(categoriesDaoProvider).getActiveCategories(newType);
                  if (mounted) {
                    setState(() {
                      _transactionType = newType;
                      _currentCategories = cats;
                      _selectedCategoryId = cats.isNotEmpty ? cats.first.id : null;
                      _userManuallyChangedTax = false;
                      _inferTaxCategory();
                    });
                  }
                },
              ),
            ),
            const SizedBox(height: 10),

            // Date Selector Bar
            _buildDateSelectorRow(theme, isThai),
            const SizedBox(height: 10),

            // 2. Big Amount Display (Interactive Modern Native Numeric Input with Smooth Transition & Thousands Commas)
            AnimatedContainer(
              duration: const Duration(milliseconds: 340),
              curve: Curves.easeInOutCubic,
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
              decoration: BoxDecoration(
                color: amountBgColor,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: amountBorderColor, width: 1.5),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_transactionType == 'transfer')
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        isThai ? 'จำนวนเงินที่โอนออก ($srcCurrency)' : 'Transfer Out Amount ($srcCurrency)',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                        ),
                      ),
                    )
                  else if (srcCurrency != 'THB')
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        isThai ? 'สกุลเงิน $srcCurrency' : 'Currency: $srcCurrency',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                        ),
                      ),
                    ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Text(
                        srcSymbol.trim(),
                        style: TextStyle(
                          fontSize: dynamicAmountFontSize * 0.92,
                          fontWeight: FontWeight.bold,
                          color: amountTextColor,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _amountController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                            signed: true,
                          ),
                          textInputAction: TextInputAction.done,
                          inputFormatters: const [
                            AmountExpressionInputFormatter(maxDecimalDigits: 2),
                          ],
                          textAlign: TextAlign.left,
                          style: VaultTheme.tabular(
                            fontSize: dynamicAmountFontSize,
                            fontWeight: FontWeight.bold,
                            color: amountTextColor,
                          ),
                          decoration: InputDecoration(
                            hintText: '0.00',
                            hintStyle: TextStyle(
                              fontSize: dynamicAmountFontSize,
                              fontWeight: FontWeight.bold,
                              color: amountTextColor.withValues(alpha: 0.35),
                            ),
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                          onChanged: (val) {
                            setState(() {
                              _amountString = val;
                            });
                          },
                          onSubmitted: (_) => _applyCalculatorIfNeeded(),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Tooltip(
                        message: l10n?.calculatorToggleTooltip ??
                            (isThai ? 'เครื่องคิดเลข' : 'Calculator'),
                        child: Material(
                          color: (_isCalculatorOpen ||
                                  AmountExpressionEvaluator.hasOperator(
                                    _amountController.text,
                                  ))
                              ? amountTextColor.withValues(
                                  alpha: isDark ? 0.24 : 0.14,
                                )
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                          child: InkWell(
                            key: const Key('quick_add_calc_toggle'),
                            borderRadius: BorderRadius.circular(10),
                            onTap: () {
                              setState(() {
                                _isCalculatorOpen = !_isCalculatorOpen;
                              });
                            },
                            child: SizedBox(
                              width: 44,
                              height: 44,
                              child: Icon(
                                _isCalculatorOpen
                                    ? Icons.calculate_rounded
                                    : Icons.calculate_outlined,
                                size: 22,
                                color: amountTextColor,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            CalculatorAmountBar(
              controller: _amountController,
              currencySymbol: srcSymbol.trim(),
              isExpanded: _isCalculatorOpen,
              accentColor: amountTextColor,
              isSpecialProjectMode: isProjectMode,
              onChanged: () {
                setState(() {
                  _amountString = _amountController.text;
                });
              },
            ),
            const SizedBox(height: 12),

            // 3. Category & Account & Note Fields based on Type
            if (_transactionType == 'transfer') ...[
              _buildTransferAccountsRow(theme, isThai),
              const SizedBox(height: 12),
              TextField(
                controller: _noteController,
                decoration: InputDecoration(
                  labelText: isThai ? 'ชื่อรายการ / บันทึกย่อ' : 'Title / Note',
                  hintText: isThai ? 'บันทึกช่วยจำ' : 'Note',
                  prefixIcon: const Icon(Icons.edit_note_outlined, size: 20),
                  prefixIconConstraints: const BoxConstraints(minWidth: 36),
                  border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                ),
              ),
              const SizedBox(height: 12),
              _buildCrossCurrencyTransferCard(theme),
              _buildRemittanceSection(theme),
            ] else ...[
              // Expense & Income: Category Dropdown (with + Add New inside)
              _buildCategoryDropdown(theme, isThai),
              if (_selectedPolicyId != null) ...[
                const SizedBox(height: 8),
                _buildSelectedPolicyBanner(theme, isThai),
              ],
              const SizedBox(height: 12),
              // Row 1: Note (Full width for clear typing)
              TextField(
                controller: _noteController,
                decoration: InputDecoration(
                  labelText: isThai ? 'ชื่อรายการ / บันทึก' : 'Title / Note',
                  hintText: isThai ? 'เช่น เงินเดือน, กาแฟ, ข้าวกลางวัน' : 'e.g. Salary, Coffee, Lunch',
                  prefixIcon: const Icon(Icons.edit_note_outlined, size: 20),
                  prefixIconConstraints: const BoxConstraints(minWidth: 36),
                  border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                ),
                onChanged: (val) {
                  if (_transactionType == 'income') {
                    setState(() {
                      _inferTaxCategory(val, _selectedCategoryId);
                    });
                  }
                },
              ),
              const SizedBox(height: 12),
              // Row 2: Account selector (Full width with icon and balance preview)
              _buildAccountDropdownCompact(theme, isThai),
              if (_transactionType == 'income') ...[
                const SizedBox(height: 12),
                // Income: Row: Tax Dropdown (flex 3) + Compact Accrued Button (flex 2)
                _buildIncomeTaxAndAccruedRow(theme, isThai),
              ],
              const SizedBox(height: 12),
            ],

            // 4. Additional Options (Project, Recurring)
            _buildAdditionalOptions(theme),
            const SizedBox(height: 16),

            // 5. Submit Button
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: isProjectMode
                      ? projectButtonBg
                      : (_transactionType == 'expense'
                          ? VaultTheme.negative(context)
                          : (_transactionType == 'income'
                              ? VaultTheme.positive(context)
                              : transferBlue)),
                  foregroundColor: isProjectMode
                      ? Colors.white
                      : (_transactionType == 'transfer'
                          ? (isDark ? const Color(0xFF082032) : Colors.white)
                          : (isDark ? const Color(0xFF161311) : Colors.white)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                icon: Icon(
                  isProjectMode ? Icons.flight_takeoff_rounded : Icons.check,
                  size: 20,
                ),
                label: Text(
                  isProjectMode
                      ? (l10n?.specialProjectModeSaveButton(activeModeProject.name) ??
                          (isThai
                              ? 'บันทึกลงโครงการ: ${activeModeProject.name}'
                              : 'Save to Project: ${activeModeProject.name}'))
                      : (isThai ? 'บันทึกรายการ' : 'Save Transaction'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold),
                ),
                onPressed: _submitTransaction,
              ),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
            if (canUseProjectMode)
              Positioned(
                right: 16,
                bottom: 16,
                child: FloatingAirplaneButton(
                  key: const Key('quick_add_airplane_mode_btn'),
                  isProjectMode: isProjectMode,
                  tooltip: isProjectMode
                      ? (l10n?.specialProjectModeOffAction ??
                          (isThai ? 'ปิดโหมดโครงการพิเศษ' : 'Exit Special Project Mode'))
                      : (l10n?.specialProjectModeOnAction ??
                          (isThai ? 'เปิดโหมดโครงการพิเศษ' : 'Enter Special Project Mode')),
                  onPressed: _handleAirplaneToggle,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildDateSelectorRow(ThemeData theme, bool isThai) {
    final now = DateTime.now();
    final isToday = _transactionDate.year == now.year &&
        _transactionDate.month == now.month &&
        _transactionDate.day == now.day;
    final y = now.subtract(const Duration(days: 1));
    final isYesterday = _transactionDate.year == y.year &&
        _transactionDate.month == y.month &&
        _transactionDate.day == y.day;
    final isOther = !isToday && !isYesterday;

    final dateFormatted = DateFormat('d MMM yyyy', isThai ? 'th' : 'en_US').format(_transactionDate);

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          Icon(Icons.calendar_today_outlined, size: 16, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 8),
          ChoiceChip(
            label: Text(
              isThai ? 'วันนี้' : 'Today',
              style: TextStyle(
                fontSize: 12,
                fontWeight: isToday ? FontWeight.bold : FontWeight.normal,
              ),
            ),
            selected: isToday,
            onSelected: (val) {
              if (val) {
                final cur = DateTime.now();
                setState(() {
                  _transactionDate = DateTime(cur.year, cur.month, cur.day, _transactionDate.hour, _transactionDate.minute);
                });
              }
            },
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 4),
          ),
          const SizedBox(width: 6),
          ChoiceChip(
            label: Text(
              isThai ? 'เมื่อวาน' : 'Yesterday',
              style: TextStyle(
                fontSize: 12,
                fontWeight: isYesterday ? FontWeight.bold : FontWeight.normal,
              ),
            ),
            selected: isYesterday,
            onSelected: (val) {
              if (val) {
                final prev = DateTime.now().subtract(const Duration(days: 1));
                setState(() {
                  _transactionDate = DateTime(prev.year, prev.month, prev.day, _transactionDate.hour, _transactionDate.minute);
                });
              }
            },
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 4),
          ),
          const SizedBox(width: 6),
          ActionChip(
            avatar: Icon(
              Icons.edit_calendar_outlined,
              size: 15,
              color: isOther ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant,
            ),
            label: Text(
              isOther ? dateFormatted : (isThai ? 'ระบุวันที่' : 'Custom Date'),
              style: TextStyle(
                fontSize: 12,
                fontWeight: isOther ? FontWeight.bold : FontWeight.normal,
                color: isOther ? theme.colorScheme.primary : null,
              ),
            ),
            onPressed: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _transactionDate,
                firstDate: DateTime(2000),
                lastDate: DateTime(2100),
              );
              if (picked != null) {
                setState(() {
                  _transactionDate = DateTime(picked.year, picked.month, picked.day, _transactionDate.hour, _transactionDate.minute);
                });
              }
            },
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 4),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryDropdown(ThemeData theme, bool isThai) {
    final selectedCat = _currentCategories.where((c) => c.id == _selectedCategoryId).firstOrNull ??
        (_currentCategories.isNotEmpty ? _currentCategories.first : null);

    final displayName = selectedCat != null
        ? (isThai ? selectedCat.nameTh : (selectedCat.nameEn.trim().isNotEmpty ? selectedCat.nameEn : selectedCat.nameTh))
        : (isThai ? 'เลือกหมวดหมู่' : 'Select Category');

    return InkWell(
      onTap: () async {
        final chosen = await CategoryPickerSheet.show(
          context,
          categoryType: _transactionType,
          selectedCategoryId: _selectedCategoryId,
        );
        if (chosen != null && mounted) {
          final updatedCats = await ref.read(categoriesDaoProvider).getActiveCategories(_transactionType);
          setState(() {
            _currentCategories = updatedCats;
            _selectedCategoryId = chosen.id;
            _userManuallyChangedTax = false;
            if (_transactionType == 'income') {
              _inferTaxCategory(_noteController.text, chosen.id);
            }
          });

          final isInsuranceCat = chosen.id == 'cat-exp-0000-4000-8000-000000000015' ||
              chosen.nameTh.contains('ประกัน') ||
              chosen.nameEn.toLowerCase().contains('insurance');
          if (isInsuranceCat && _transactionType == 'expense') {
            await _selectInsurancePolicy();
          }
        }
      },
      borderRadius: const BorderRadius.all(Radius.circular(10)),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: isThai ? 'หมวดหมู่ (Category)' : 'Category',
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
                    size: 28,
                    iconSize: 16,
                  ),
                )
              : const Icon(Icons.category_outlined, size: 20),
          prefixIconConstraints: const BoxConstraints(minWidth: 36),
          suffixIcon: const Icon(Icons.chevron_right_rounded, size: 20),
          border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        ),
        child: Text(
          displayName,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: selectedCat != null ? FontWeight.w600 : FontWeight.normal,
            color: selectedCat != null ? VaultTheme.primaryText(context) : VaultTheme.secondaryText(context),
          ),
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }

  Widget _buildSelectedPolicyBanner(ThemeData theme, bool isThai) {
    final positive = VaultTheme.positive(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: positive.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: positive.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(Icons.verified_user_rounded, color: positive, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _selectedPolicyName ?? 'กรมธรรม์ประกันภัย',
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                    color: VaultTheme.primaryText(context),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  isThai ? 'ผูกกับกรมธรรม์นี้ (นับเป็นเงินสะสมใน Net Worth)' : 'Linked to policy (counted in Net Worth)',
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 11,
                    color: VaultTheme.secondaryText(context),
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            onPressed: _selectInsurancePolicy,
            child: Text(isThai ? 'เปลี่ยน' : 'Change', style: const TextStyle(fontSize: 12)),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 16),
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
            tooltip: 'ยกเลิกการผูกกรมธรรม์',
            onPressed: () {
              setState(() {
                _selectedPolicyId = null;
                _selectedPolicyName = null;
                if (_tag != null) {
                  final tagsList = _tag!.split(',').where((t) => !t.startsWith('policy:')).toList();
                  _tag = tagsList.isNotEmpty ? tagsList.join(',') : null;
                }
              });
            },
          ),
        ],
      ),
    );
  }

  Future<void> _selectInsurancePolicy() async {
    final insuranceDao = ref.read(insuranceDaoProvider);
    var policies = await insuranceDao.getAllPolicies();
    if (policies.isEmpty) {
      final defaultPolicy = await insuranceDao.getOrCreateDefaultSavingsPolicy();
      policies = [defaultPolicy];
    }
    if (!mounted) return;

    final chosen = await showModalBottomSheet<InsurancePolicy>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          decoration: BoxDecoration(
            color: VaultTheme.surface(ctx),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          child: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: VaultTheme.border(ctx),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: VaultTheme.positive(ctx).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(Icons.shield_outlined, color: VaultTheme.positive(ctx), size: 20),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'เลือกกรมธรรม์ที่ต้องการชำระ',
                            style: TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: VaultTheme.primaryText(ctx),
                            ),
                          ),
                          Text(
                            'ระบบจะดึงยอดเบี้ยประกันให้อัตโนมัติ',
                            style: TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              fontSize: 12,
                              color: VaultTheme.secondaryText(ctx),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: policies.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final policy = policies[index];
                      final premiumText = Money(policy.annualPremiumSatang).format(symbol: '฿');
                      final isSelected = policy.id == _selectedPolicyId;

                      return InkWell(
                        onTap: () => Navigator.of(ctx).pop(policy),
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? VaultTheme.accent(ctx).withValues(alpha: 0.1)
                                : VaultTheme.surface(ctx),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isSelected
                                  ? VaultTheme.accent(ctx)
                                  : VaultTheme.border(ctx),
                              width: isSelected ? 1.5 : 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                policy.insuranceType == 'savings' || policy.insuranceType == 'endowment'
                                    ? Icons.savings_outlined
                                    : Icons.verified_user_outlined,
                                color: isSelected ? VaultTheme.accent(ctx) : VaultTheme.positive(ctx),
                                size: 24,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      policy.policyName,
                                      style: TextStyle(
                                        fontFamily: VaultTheme.fontFamily,
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                        color: VaultTheme.primaryText(ctx),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'เบี้ยต่อปี: $premiumText',
                                      style: TextStyle(
                                        fontFamily: VaultTheme.fontFamily,
                                        fontSize: 12,
                                        color: VaultTheme.secondaryText(ctx),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (isSelected)
                                Icon(Icons.check_circle, color: VaultTheme.accent(ctx), size: 20),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () async {
                    Navigator.of(ctx).pop();
                    final changed = await InsurancePolicyFormDialog.show(context);
                    if (changed == true && mounted) {
                      final updated = await insuranceDao.getAllPolicies();
                      if (updated.isNotEmpty) {
                        _applySelectedPolicy(updated.last);
                      }
                    }
                  },
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('เพิ่มกรมธรรม์ใหม่'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (chosen != null && mounted) {
      _applySelectedPolicy(chosen);
    }
  }

  void _applySelectedPolicy(InsurancePolicy policy) {
    setState(() {
      _selectedPolicyId = policy.id;
      _selectedPolicyName = policy.policyName;
      final whole = policy.annualPremiumSatang ~/ 100;
      final frac = policy.annualPremiumSatang % 100;
      final raw = frac == 0
          ? '$whole'
          : '$whole.${frac.toString().padLeft(2, '0')}';
      _amountString = ThousandsSeparatorInputFormatter.formatRaw(raw);
      _amountController.text = _amountString;
      if (_noteController.text.trim().isEmpty || _noteController.text.startsWith('ชำระเบี้ย')) {
        _noteController.text = 'ชำระเบี้ย ${policy.policyName}';
        _note = _noteController.text;
      }
      _tag = 'policy:${policy.id},deduction:life_insurance';
    });
  }

  Future<void> _showAccountPickerSheet(BuildContext context, bool isThai, {bool isDestination = false}) async {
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
                      isDestination
                          ? (isThai ? 'เลือกบัญชีปลายทาง' : 'Select Destination Account')
                          : (isThai ? 'เลือกบัญชีที่ทำรายการ' : 'Select Account'),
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
                          final badgeColor = isCreditCard
                              ? (VaultTheme.isDark(ctx) ? const Color(0xFFFB923C) : Colors.deepOrange)
                              : VaultTheme.accent(ctx);
                          return CircleAvatar(
                            radius: 18,
                            backgroundColor: badgeColor.withValues(alpha: 0.12),
                            child: CategoryIconHelper.buildIconWidget(
                              acc.icon ?? (isCreditCard ? 'credit_card' : 'account_balance_wallet'),
                              size: 20,
                              color: badgeColor,
                            ),
                          );
                        },
                      ),
                      title: Row(
                        children: [
                          Flexible(
                            child: Text(
                              acc.name,
                              style: TextStyle(
                                fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                                fontSize: 14,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (acc.isDefault) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                              decoration: BoxDecoration(
                                color: Theme.of(context).colorScheme.primaryContainer,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.star, size: 10, color: Theme.of(context).colorScheme.primary),
                                  const SizedBox(width: 2),
                                  Text(
                                    isThai ? 'บัญชีหลัก' : 'Default',
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.bold,
                                      color: Theme.of(context).colorScheme.primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                      subtitle: Text(
                        '${acc.currencyCode} • ${isCreditCard ? (isThai ? "บัตรเครดิต" : "Credit Card") : (isThai ? "บัญชีเงินฝาก" : "Bank Account")}',
                        style: TextStyle(fontSize: 12, color: VaultTheme.secondaryText(ctx)),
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

  Widget _buildAccountDropdownCompact(ThemeData theme, bool isThai) {
    final validAccount = _accounts.where((a) => a.id == _selectedAccountId).firstOrNull ??
        (_accounts.isNotEmpty ? _accounts.first : null);

    return InkWell(
      onTap: () => _showAccountPickerSheet(context, isThai, isDestination: false),
      borderRadius: const BorderRadius.all(Radius.circular(10)),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: isThai ? 'บัญชีที่ใช้ทำรายการ' : 'Account',
          prefixIcon: Padding(
            padding: const EdgeInsets.only(left: 8, right: 6),
            child: Builder(
              builder: (context) {
                final iconStr = validAccount?.icon ?? (validAccount?.accountType == 'credit_card' ? 'credit_card' : 'account_balance_wallet');
                return SizedBox(
                  width: 20,
                  height: 20,
                  child: Center(
                    child: CategoryIconHelper.buildIconWidget(
                      iconStr,
                      size: 20,
                      color: VaultTheme.accent(context),
                    ),
                  ),
                );
              },
            ),
          ),
          prefixIconConstraints: const BoxConstraints(minWidth: 36, minHeight: 24),
          suffixIcon: const Icon(Icons.expand_more_rounded, size: 22),
          border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        ),
        child: Text(
          validAccount != null
              ? '${validAccount.name} (${validAccount.currencyCode})'
              : (isThai ? 'เลือกบัญชี' : 'Select Account'),
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: validAccount != null ? FontWeight.w600 : FontWeight.normal,
            color: validAccount != null ? VaultTheme.primaryText(context) : VaultTheme.secondaryText(context),
          ),
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }

  Widget _buildTransferAccountsRow(ThemeData theme, bool isThai) {
    final srcAcc = _accounts.where((a) => a.id == _selectedAccountId).firstOrNull ??
        (_accounts.isNotEmpty ? _accounts.first : null);
    final destAccounts = _accounts.where((a) => a.id != _selectedAccountId).toList();
    final destAcc = destAccounts.where((a) => a.id == _selectedDestinationAccountId).firstOrNull ??
        (destAccounts.isNotEmpty ? destAccounts.first : null);

    return Row(
      children: [
        Expanded(
          child: InkWell(
            onTap: () => _showAccountPickerSheet(context, isThai, isDestination: false),
            borderRadius: BorderRadius.circular(10),
            child: InputDecorator(
              decoration: InputDecoration(
                labelText: isThai ? 'จากบัญชี' : 'From',
                suffixIcon: const Icon(Icons.expand_more_rounded, size: 18),
                border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              ),
              child: Text(
                srcAcc != null ? '${srcAcc.name} (${srcAcc.currencyCode})' : '-',
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Icon(
            Icons.arrow_forward_rounded,
            size: 18,
            color: VaultTheme.transferColor(context),
          ),
        ),
        Expanded(
          child: InkWell(
            onTap: () => _showAccountPickerSheet(context, isThai, isDestination: true),
            borderRadius: BorderRadius.circular(10),
            child: InputDecorator(
              decoration: InputDecoration(
                labelText: isThai ? 'ไปยังบัญชี' : 'To',
                suffixIcon: const Icon(Icons.expand_more_rounded, size: 18),
                border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              ),
              child: Text(
                destAcc != null ? '${destAcc.name} (${destAcc.currencyCode})' : '-',
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildIncomeTaxAndAccruedRow(ThemeData theme, bool isThai) {
    return Row(
      children: [
        Expanded(
          flex: 3,
          child: AppDropdownFormField<String>(
            key: ValueKey('tax_cat_$_selectedTaxCategory'),
            initialValue: _selectedTaxCategory,
            isExpanded: true,
            menuMaxHeight: 250,
            decoration: InputDecoration(
              labelText: isThai ? 'ประเภทภาษี' : 'Tax Type',
              prefixIcon: const Icon(Icons.receipt_long_outlined, size: 18),
              prefixIconConstraints: const BoxConstraints(minWidth: 32),
              border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
            ),
            items: [
              DropdownMenuItem(
                value: '40_1',
                child: Text(isThai ? '40(1) เงินเดือน / พ.ต.ส.' : '40(1) Salary', overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
              ),
              DropdownMenuItem(
                value: '40_2',
                child: Text(isThai ? '40(2) ค่าเวร / เบี้ยเลี้ยง' : '40(2) Shift/DF', overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
              ),
              DropdownMenuItem(
                value: '40_6',
                child: Text(isThai ? '40(6) วิชาชีพแพทย์' : '40(6) Medical', overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
              ),
              DropdownMenuItem(
                value: '40_8',
                child: Text(isThai ? '40(8) อื่นๆ' : '40(8) Other', overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
              ),
              DropdownMenuItem(
                value: 'non_taxable',
                child: Text(isThai ? 'ยกเว้นภาษี' : 'Non-taxable', overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
              ),
            ],
            onChanged: (val) {
              if (val != null) {
                setState(() {
                  _selectedTaxCategory = val;
                  _userManuallyChangedTax = true;
                });
              }
            },
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 2,
          child: _buildCompactAccruedButton(theme, isThai),
        ),
      ],
    );
  }

  Widget _buildCompactAccruedButton(ThemeData theme, bool isThai) {
    if (!_isAccruedIncome) {
      return SizedBox(
        height: 46,
        child: OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            side: BorderSide(color: theme.colorScheme.outlineVariant),
          ),
          icon: const Icon(Icons.schedule, size: 16),
          label: Text(
            isThai ? 'ค้างรับ/ตกเบิก' : 'Accrued',
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11.5),
          ),
          onPressed: () {
            final prevMonthDate = DateTime(_transactionDate.year, _transactionDate.month - 1, 1);
            setState(() {
              _isAccruedIncome = true;
              _recurringWorkPeriodOffset = 'prev_month';
              _accruedWorkPeriod = '${prevMonthDate.year}-${prevMonthDate.month.toString().padLeft(2, '0')}';
            });
          },
        ),
      );
    }

    final displayText = _formatWorkPeriodShort(_accruedWorkPeriod, isThai);

    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer.withValues(alpha: 0.4),
        border: Border.all(color: theme.colorScheme.primary, width: 1.2),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () async {
                final parts = _accruedWorkPeriod.split('-');
                final curYear = parts.length == 2 ? int.tryParse(parts[0]) ?? DateTime.now().year : DateTime.now().year;
                final curMonth = parts.length == 2 ? int.tryParse(parts[1]) ?? DateTime.now().month : DateTime.now().month;
                final picked = await showDatePicker(
                  context: context,
                  initialDate: DateTime(curYear, curMonth),
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now().add(const Duration(days: 365)),
                );
                if (picked != null) {
                  setState(() {
                    _accruedWorkPeriod = '${picked.year}-${picked.month.toString().padLeft(2, '0')}';
                  });
                }
              },
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.hourglass_top, size: 13, color: theme.colorScheme.primary),
                  const SizedBox(width: 3),
                  Flexible(
                    child: Text(
                      displayText,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                  Icon(Icons.arrow_drop_down, size: 14, color: theme.colorScheme.primary),
                ],
              ),
            ),
          ),
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              setState(() {
                _isAccruedIncome = false;
              });
            },
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: Icon(Icons.close, size: 15, color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAdditionalOptions(ThemeData theme) {
    final isThai = Localizations.localeOf(context).languageCode == 'th';

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
        dense: true,
        visualDensity: VisualDensity.compact,
        leading: Icon(
          Icons.tune,
          size: 18,
          color: (_isRecurring || _selectedProjectId != null)
              ? theme.colorScheme.primary
              : null,
        ),
        title: Text(
          isThai ? 'ตัวเลือกเพิ่มเติม (โครงการ, รายการประจำ)' : 'Additional Options (Project, Recurring)',
          style: theme.textTheme.bodySmall?.copyWith(
            fontWeight: (_isRecurring || _selectedProjectId != null) ? FontWeight.bold : FontWeight.normal,
          ),
        ),
        subtitle: (_isRecurring || _selectedProjectId != null)
            ? Text(
                '${_selectedProjectId != null ? (isThai ? "มีโครงการ " : "Project linked ") : ""}${_isRecurring ? (isThai ? "(รายการประจำ)" : "(Recurring)") : ""}',
                style: TextStyle(fontSize: 11, color: theme.colorScheme.primary),
              )
            : null,
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        children: [
          // Project Selector (Header separated above dropdown so popup overlay never obscures the title!)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isThai ? 'โครงการพิเศษ (Special Project)' : 'Special Project',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
              const SizedBox(height: 6),
              AppDropdownFormField<String?>(
                isExpanded: true,
                menuMaxHeight: 220,
                decoration: InputDecoration(
                  hintText: isThai ? 'เลือกโครงการ (หรือไม่ระบุ)' : 'Select Project (or none)',
                  prefixIcon: const Icon(Icons.folder_special_outlined, size: 18),
                  border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(10))),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                ),
                initialValue: _selectedProjectId,
                items: [
                  DropdownMenuItem(value: null, child: Text(isThai ? 'ไม่ระบุโครงการ' : 'No Project', style: const TextStyle(fontSize: 13))),
                  ..._projects.map((p) => DropdownMenuItem(
                        value: p.id,
                        child: Text(p.name, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
                      )),
                ],
                onChanged: (val) => setState(() => _selectedProjectId = val),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Recurring Options Box
          Container(
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: theme.colorScheme.outlineVariant),
            ),
            child: Column(
              children: [
                CheckboxListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                  dense: true,
                  title: Text(isThai ? 'ตั้งเป็นรายการประจำ (Recurring)' : 'Recurring Transaction', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  subtitle: Text(isThai ? 'บันทึกซ้ำอัตโนมัติตามรอบที่กำหนด' : 'Repeat transaction on schedule', style: const TextStyle(fontSize: 11)),
                  value: _isRecurring,
                  onChanged: (val) => setState(() => _isRecurring = val ?? false),
                ),
                if (_isRecurring) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Divider(height: 1),
                        const SizedBox(height: 10),
                        AppDropdownFormField<String>(
                          isExpanded: true,
                          menuMaxHeight: 200,
                          decoration: InputDecoration(
                            labelText: isThai ? 'ความถี่ (Frequency)' : 'Frequency',
                            border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(8))),
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          ),
                          initialValue: _recurringFrequency,
                          items: [
                            DropdownMenuItem(value: 'daily', child: Text(isThai ? 'ทุกวัน (Daily)' : 'Daily', style: const TextStyle(fontSize: 12))),
                            DropdownMenuItem(value: 'weekly', child: Text(isThai ? 'ทุกสัปดาห์ (Weekly)' : 'Weekly', style: const TextStyle(fontSize: 12))),
                            DropdownMenuItem(value: 'monthly', child: Text(isThai ? 'ทุกเดือน (Monthly)' : 'Monthly', style: const TextStyle(fontSize: 12))),
                          ],
                          onChanged: (val) => setState(() => _recurringFrequency = val ?? 'monthly'),
                        ),
                        const SizedBox(height: 8),
                        if (_recurringFrequency == 'monthly')
                          AppDropdownFormField<int>(
                            isExpanded: true,
                            menuMaxHeight: 200,
                            decoration: InputDecoration(
                              labelText: isThai ? 'ทุกวันที่ของเดือน' : 'Day of Month',
                              border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(8))),
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            ),
                            initialValue: _recurringDayOfMonth,
                            items: List.generate(31, (i) => i + 1)
                                .map((day) => DropdownMenuItem(value: day, child: Text(isThai ? 'วันที่ $day ของทุกเดือน' : 'Day $day of month', style: const TextStyle(fontSize: 12))))
                                .toList(),
                            onChanged: (val) => setState(() => _recurringDayOfMonth = val ?? 1),
                          ),
                        if (_recurringFrequency == 'weekly')
                          AppDropdownFormField<int>(
                            isExpanded: true,
                            menuMaxHeight: 200,
                            decoration: InputDecoration(
                              labelText: isThai ? 'ทุกวันในสัปดาห์' : 'Day of Week',
                              border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(8))),
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            ),
                            initialValue: _recurringDayOfWeek,
                            items: [
                              DropdownMenuItem(value: 1, child: Text(isThai ? 'วันจันทร์' : 'Monday', style: const TextStyle(fontSize: 12))),
                              DropdownMenuItem(value: 2, child: Text(isThai ? 'วันอังคาร' : 'Tuesday', style: const TextStyle(fontSize: 12))),
                              DropdownMenuItem(value: 3, child: Text(isThai ? 'วันพุธ' : 'Wednesday', style: const TextStyle(fontSize: 12))),
                              DropdownMenuItem(value: 4, child: Text(isThai ? 'วันพฤหัสบดี' : 'Thursday', style: const TextStyle(fontSize: 12))),
                              DropdownMenuItem(value: 5, child: Text(isThai ? 'วันศุกร์' : 'Friday', style: const TextStyle(fontSize: 12))),
                              DropdownMenuItem(value: 6, child: Text(isThai ? 'วันเสาร์' : 'Saturday', style: const TextStyle(fontSize: 12))),
                              DropdownMenuItem(value: 7, child: Text(isThai ? 'วันอาทิตย์' : 'Sunday', style: const TextStyle(fontSize: 12))),
                            ],
                            onChanged: (val) => setState(() => _recurringDayOfWeek = val ?? 1),
                          ),
                        if (_transactionType == 'income') ...[
                          const SizedBox(height: 8),
                          AppDropdownFormField<String>(
                            isExpanded: true,
                            menuMaxHeight: 200,
                            decoration: InputDecoration(
                              labelText: isThai ? 'รอบเดือนทำงาน (Work Period)' : 'Work Period Reference',
                              border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(8))),
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            ),
                            initialValue: _recurringWorkPeriodOffset,
                            items: [
                              DropdownMenuItem(
                                value: 'prev_month',
                                child: Text(
                                  isThai ? 'เดือนก่อนหน้า (N - 1) เช่น ค่าเวร, ค่าตอบแทนพิเศษ' : 'Previous Month (N - 1)',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                              DropdownMenuItem(
                                value: 'same_month',
                                child: Text(
                                  isThai ? 'เดือนเดียวกัน (เดือนปัจจุบัน) เช่น เงินเดือน' : 'Same Month (Current Month)',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                            ],
                            onChanged: (val) {
                              if (val != null) {
                                setState(() => _recurringWorkPeriodOffset = val);
                              }
                            },
                          ),
                        ],
                        const SizedBox(height: 6),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: Text(isThai ? 'บันทึกรายการอัตโนมัติ (Auto-post)' : 'Auto-post Transaction', style: const TextStyle(fontSize: 12)),
                          subtitle: Text(isThai ? 'บันทึกเข้าบัญชีทันทีเมื่อถึงกำหนด' : 'Post automatically on due date', style: const TextStyle(fontSize: 10.5)),
                          value: _recurringAutoPost,
                          onChanged: (val) => setState(() => _recurringAutoPost = val),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCrossCurrencyTransferCard(ThemeData theme) {
    return FutureBuilder<List<Account>>(
      future: ref.read(accountsDaoProvider).getActiveAccounts(),
      builder: (context, snapshot) {
        if (!snapshot.hasData || snapshot.data!.isEmpty) return const SizedBox.shrink();
        final accounts = snapshot.data!;
        _accounts = accounts;
        final srcAcc = _currentSourceAccount;
        final dstAcc = _currentDestinationAccount;

        final dstCurrency = dstAcc?.currencyCode ?? 'THB';
        final srcCurrency = srcAcc?.currencyCode ?? 'THB';

        // Show only if cross-currency
        if (srcCurrency == dstCurrency) {
          return const SizedBox.shrink();
        }

        final isThai = Localizations.localeOf(context).languageCode == 'th';
        final isDark = theme.brightness == Brightness.dark;
        final parsedSrc =
            double.tryParse(_amountString.replaceAll(',', '').trim()) ?? 0.0;
        final parsedDst =
            double.tryParse(_usdAmountString.replaceAll(',', '').trim()) ?? 0.0;
        String fxHint = '';
        if (parsedSrc > 0 && parsedDst > 0) {
          if (srcCurrency == 'THB' && dstCurrency == 'USD') {
            final rate = parsedSrc / parsedDst; // THB / USD
            fxHint = isThai ? 'อัตราแลกเปลี่ยนโดยประมาณ: 1 USD ≈ ${rate.toStringAsFixed(2)} THB' : 'Approx. Exchange Rate: 1 USD ≈ ${rate.toStringAsFixed(2)} THB';
          } else if (srcCurrency == 'USD' && dstCurrency == 'THB') {
            final rate = parsedDst / parsedSrc; // THB / USD
            fxHint = isThai ? 'อัตราแลกเปลี่ยนโดยประมาณ: 1 USD ≈ ${rate.toStringAsFixed(2)} THB' : 'Approx. Exchange Rate: 1 USD ≈ ${rate.toStringAsFixed(2)} THB';
          } else {
            final rate = parsedSrc / parsedDst;
            fxHint = isThai ? 'อัตราแลกเปลี่ยนโดยประมาณ: 1 $dstCurrency ≈ ${rate.toStringAsFixed(2)} $srcCurrency' : 'Approx. Exchange Rate: 1 $dstCurrency ≈ ${rate.toStringAsFixed(2)} $srcCurrency';
          }
        }

        final cardTitle = dstCurrency == 'THB'
            ? (isThai ? 'ยอดเงินบาทปลายทางที่ได้รับ (THB)' : 'Destination Amount Received (THB)')
            : (isThai ? 'ยอดเงินปลายทาง ($dstCurrency)' : 'Destination Amount ($dstCurrency)');
        final prefixSymbol = dstCurrency == 'USD' ? '\$ ' : (dstCurrency == 'THB' ? '฿ ' : '$dstCurrency ');

        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : const Color(0xFFEEF2FF),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDark ? const Color(0xFF334155) : const Color(0xFF818CF8).withValues(alpha: 0.5),
              width: 1.5,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF0F172A) : const Color(0xFFE0E7FF),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.currency_exchange,
                      size: 18,
                      color: isDark ? const Color(0xFF818CF8) : const Color(0xFF4338CA),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      cardTitle,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: isDark ? const Color(0xFFF8FAFC) : const Color(0xFF312E81),
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF334155) : const Color(0xFFC7D2FE),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      dstCurrency,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: isDark ? const Color(0xFFE2E8F0) : const Color(0xFF3730A3),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _usdController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: const [
                  ThousandsSeparatorInputFormatter(maxDecimalDigits: 2),
                ],
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A),
                ),
                decoration: InputDecoration(
                  prefixIcon: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Text(
                      prefixSymbol,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: isDark ? const Color(0xFF818CF8) : const Color(0xFF4338CA),
                      ),
                    ),
                  ),
                  prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
                  hintText: '0.00',
                  hintStyle: TextStyle(
                    color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                  ),
                  filled: true,
                  fillColor: isDark ? const Color(0xFF0F172A) : Colors.white,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: isDark ? const Color(0xFF334155) : const Color(0xFFC7D2FE),
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: isDark ? const Color(0xFF334155) : const Color(0xFFC7D2FE),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: isDark ? const Color(0xFF818CF8) : const Color(0xFF4338CA),
                      width: 2,
                    ),
                  ),
                ),
                onChanged: (val) {
                  setState(() {
                    _usdAmountString = val;
                  });
                },
              ),
              if (fxHint.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  fxHint,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildRemittanceSection(ThemeData theme) {
    return FutureBuilder<List<dynamic>>(
      future: Future.wait([
        ref.read(accountsDaoProvider).getActiveAccounts(),
        ref.read(remittancesDaoProvider).getRemainingForeignPrincipalSatang(),
      ]),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const SizedBox.shrink();
        final accounts = snapshot.data![0] as List<Account>;
        final remainingPrincipalSatang = snapshot.data![1] as int;

        Account? src;
        Account? dst;
        for (final a in accounts) {
          if (a.id == _selectedAccountId) src = a;
          if (a.id == _selectedDestinationAccountId) dst = a;
        }

        final isOffshoreToDomestic = src != null && dst != null && (!src.isDomestic && dst.isDomestic);

        if (!isOffshoreToDomestic) {
          return const SizedBox.shrink();
        }

        final isThai = Localizations.localeOf(context).languageCode == 'th';
        final srcClean = _amountString.replaceAll(',', '').trim();
        final dstClean = _usdAmountString.replaceAll(',', '').trim();
        final currentMoney = Money.tryParse(srcClean) ?? const Money.zero();
        final secondaryMoney = Money.tryParse(dstClean) ?? const Money.zero();
        final currentAmountThbSatang = src.currencyCode != 'THB'
            ? (secondaryMoney.inSatang > 0
                ? secondaryMoney.inSatang
                : ((Decimal.tryParse(srcClean) ?? Decimal.zero) *
                        Decimal.fromInt(35) *
                        Decimal.fromInt(100))
                    .round()
                    .toBigInt()
                    .toInt())
            : currentMoney.inSatang;

        final isWithinPrincipal = remainingPrincipalSatang >= currentAmountThbSatang;
        final currentYear = DateTime.now().year;
        final yearList = List.generate(currentYear - 2020 + 1, (i) => currentYear - i);
        final isDark = VaultTheme.isDark(context);
        final surface = VaultTheme.surface(context);
        final surfaceSubtle = VaultTheme.surfaceSubtle(context);
        final border = VaultTheme.border(context);
        final primaryText = VaultTheme.primaryText(context);
        final secondaryText = VaultTheme.secondaryText(context);
        final accent = VaultTheme.accent(context);
        final positive = VaultTheme.positive(context);
        final warnCol = isDark ? const Color(0xFFFB923C) : Colors.deepOrange.shade800;

        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: isDark ? 0.12 : 0.07),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: accent.withValues(alpha: isDark ? 0.35 : 0.28)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.flight_land, color: accent, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isThai ? 'ตรวจพบ: นำเงินต่างประเทศเข้าไทย (Foreign Remittance)' : 'Detected: Foreign Remittance into Thailand',
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontWeight: FontWeight.bold,
                        color: primaryText,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // Remaining Principal FIFO display
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: border.withValues(alpha: 0.7)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            isThai ? 'เงินต้นลงทุนต่างประเทศคงเหลือ:' : 'Remaining Foreign Principal:',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              fontSize: 12,
                              color: secondaryText,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          Money(remainingPrincipalSatang).format(),
                          style: VaultTheme.tabular(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: accent,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isWithinPrincipal
                          ? (isThai
                              ? '✓ อยู่ในวงเงินต้น — ตัดเงินต้นเดิมตาม FIFO อัตโนมัติ (ได้รับยกเว้นภาษี)'
                              : '✓ Within principal limit — deducts original principal via FIFO (Tax Exempt)')
                          : (isThai
                              ? '⚠️ ยอดโอนเกินเงินต้นคงเหลือ — ส่วนเกินจะถือเป็นกำไรตามเกณฑ์ FIFO'
                              : '⚠️ Transfer exceeds remaining principal — excess is treated as assessable gain via FIFO'),
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: isWithinPrincipal ? positive : warnCol,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: AppDropdownFormField<int>(
                      isExpanded: true,
                      dropdownColor: surface,
                      style: TextStyle(fontFamily: VaultTheme.fontFamily, fontSize: 13, color: primaryText),
                      decoration: InputDecoration(
                        labelText: isThai ? 'ปีที่เกิดเงินได้ (กรณีเป็นกำไร)' : 'Tax Year Earned (if gain)',
                        filled: true,
                        fillColor: surfaceSubtle.withValues(alpha: isDark ? 0.45 : 0.35),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        isDense: true,
                      ),
                      initialValue: _remittanceTaxYearEarned > currentYear ? currentYear : _remittanceTaxYearEarned,
                      items: yearList.map((yr) => DropdownMenuItem(
                        value: yr,
                        child: Text(
                          isThai ? 'ปี $yr (พ.ศ. ${yr + 543})' : 'Year $yr (B.E. ${yr + 543})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      )).toList(),
                      onChanged: (val) {
                        if (val != null) setState(() => _remittanceTaxYearEarned = val);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: AppDropdownFormField<String>(
                      isExpanded: true,
                      dropdownColor: surface,
                      style: TextStyle(fontFamily: VaultTheme.fontFamily, fontSize: 13, color: primaryText),
                      decoration: InputDecoration(
                        labelText: isThai ? 'ประเภทเงินได้' : 'Income Type',
                        filled: true,
                        fillColor: surfaceSubtle.withValues(alpha: isDark ? 0.45 : 0.35),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        isDense: true,
                      ),
                      initialValue: _remittanceIncomeSourceType,
                      items: [
                        DropdownMenuItem(value: 'capital_gain', child: Text(isThai ? 'กำไรลงทุน' : 'Capital Gain', overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(value: 'dividend', child: Text(isThai ? 'เงินปันผล' : 'Dividend', overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(value: 'salary', child: Text(isThai ? 'เงินเดือน' : 'Salary', overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(value: 'savings_principal', child: Text(isThai ? 'เงินเก็บ' : 'Savings Principal', overflow: TextOverflow.ellipsis)),
                        DropdownMenuItem(value: 'other', child: Text(isThai ? 'อื่นๆ' : 'Other', overflow: TextOverflow.ellipsis)),
                      ],
                      onChanged: (val) {
                        if (val != null) setState(() => _remittanceIncomeSourceType = val);
                      },
                    ),
                  ),
                ],
              ),
              if (_remittanceTaxYearEarned < 2024)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    isThai
                        ? '✓ ได้รับยกเว้นภาษีตามคำสั่ง ป.162/2566 (เงินได้เกิดก่อน 1 ม.ค. 2024)'
                        : '✓ Tax exempt per Paw.162/2566 (earned before Jan 1, 2024)',
                    style: TextStyle(fontSize: 11, color: positive, fontWeight: FontWeight.bold),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

