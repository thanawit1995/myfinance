import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/theme/vault_theme.dart';
import '../../../../l10n/app_localizations.dart';
import '../domain/summary_report_engine.dart';
import 'widgets/period_comparison_panel.dart';

class PeriodComparisonScreen extends ConsumerStatefulWidget {
  final ReportGranularity granularity;
  final DateTime anchorDate;
  final bool isCashBasis;
  final ComparisonPreset initialPreset;
  final DateTimeRange? customRange;
  final bool initialBudgetedOnly;

  const PeriodComparisonScreen({
    super.key,
    required this.granularity,
    required this.anchorDate,
    required this.isCashBasis,
    required this.initialPreset,
    this.customRange,
    this.initialBudgetedOnly = false,
  });

  @override
  ConsumerState<PeriodComparisonScreen> createState() =>
      _PeriodComparisonScreenState();
}

class _PeriodComparisonScreenState
    extends ConsumerState<PeriodComparisonScreen> {
  late ComparisonPreset _preset;
  late bool _budgetedOnly;
  bool _isLandscape = false;
  bool _isLoading = true;
  PeriodComparisonTableData? _tableData;
  String? _loadedKey;

  @override
  void initState() {
    super.initState();
    _preset = widget.initialPreset;
    _budgetedOnly = widget.initialBudgetedOnly;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadData();
  }

  @override
  void dispose() {
    if (_isLandscape) {
      _applyOrientations(DeviceOrientation.values);
    }
    super.dispose();
  }

  Future<void> _applyOrientations(List<DeviceOrientation> orientations) async {
    try {
      await SystemChrome.setPreferredOrientations(orientations);
    } catch (_) {
      // Safe no-op on platforms/tests that ignore orientation overrides.
    }
  }

  Future<void> _toggleLandscape() async {
    final next = !_isLandscape;
    setState(() => _isLandscape = next);
    if (next) {
      await _applyOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      await _applyOrientations(DeviceOrientation.values);
    }
  }

  String _cacheKey(bool isThai) {
    final txVersion = ref.read(transactionsVersionProvider);
    final customPart = widget.granularity == ReportGranularity.custom
        ? '${widget.customRange?.start.millisecondsSinceEpoch}-${widget.customRange?.end.millisecondsSinceEpoch}'
        : '';
    return '${widget.granularity.name}|${_preset.name}|${widget.anchorDate.year}-${widget.anchorDate.month}-${widget.anchorDate.day}|${widget.isCashBasis}|$_budgetedOnly|$customPart|$txVersion|$isThai';
  }

  Future<void> _loadData({bool force = false}) async {
    if (!mounted) return;
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final key = _cacheKey(isThai);
    if (!force && _loadedKey == key && _tableData != null) {
      return;
    }

    setState(() => _isLoading = true);
    try {
      Set<String>? allowedCategoryIds;
      if (_budgetedOnly) {
        final budgets = await ref.read(budgetsDaoProvider).getActiveBudgets();
        final expenseCats =
            await ref.read(categoriesDaoProvider).getActiveCategories('expense');
        final excludedIds = {
          for (final c in expenseCats)
            if (c.excludeFromBudget) c.id,
        };
        allowedCategoryIds = {
          for (final b in budgets)
            if (b.limitSatang > 0 && !excludedIds.contains(b.categoryId))
              b.categoryId,
        };
      }

      final result = await SummaryReportEngine.loadComparisonTable(
        transactionsDao: ref.read(transactionsDaoProvider),
        granularity: widget.granularity,
        preset: _preset,
        anchorDate: widget.anchorDate,
        isCashBasis: widget.isCashBasis,
        isThai: isThai,
        customRange: widget.customRange,
        allowedExpenseCategoryIds: allowedCategoryIds,
      );
      if (!mounted) return;
      if (_cacheKey(isThai) == key) {
        setState(() {
          _tableData = result;
          _loadedKey = key;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final bg = VaultTheme.background(context);
    final border = VaultTheme.border(context);
    final primaryText = VaultTheme.primaryText(context);
    final accent = VaultTheme.accent(context);
    final isMobileScreen = !kIsWeb && MediaQuery.sizeOf(context).shortestSide < 600;

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          l10n.summaryCompareTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: primaryText,
            height: 1.3,
          ),
        ),
        actions: [
          if (isMobileScreen)
            IconButton(
              key: const Key('comparison_orientation_toggle'),
              icon: Icon(
                _isLandscape
                    ? Icons.stay_current_portrait_rounded
                    : Icons.screen_rotation_rounded,
                size: 21,
                color: _isLandscape ? accent : primaryText,
              ),
              tooltip: _isLandscape
                  ? (isThai ? 'กลับแนวตั้ง' : 'Portrait mode')
                  : (isThai ? 'ดูแนวนอนเต็มจอ' : 'Landscape view'),
              onPressed: _toggleLandscape,
            ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(
            height: 1,
            thickness: 0.6,
            color: border.withValues(alpha: 0.65),
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: PeriodComparisonPanel(
                isExpanded: true,
                showHeaderBar: false,
                onToggleExpanded: () => Navigator.of(context).maybePop(),
                granularity: widget.granularity,
                isThai: isThai,
                currentReport: PeriodReportData.empty(widget.anchorDate),
                selectedPreset: _preset,
                onSelectPreset: (next) {
                  setState(() {
                    _preset = next;
                    _loadedKey = null;
                  });
                  _loadData(force: true);
                },
                budgetedOnly: _budgetedOnly,
                onToggleBudgetedOnly: (val) {
                  setState(() {
                    _budgetedOnly = val;
                    _loadedKey = null;
                  });
                  _loadData(force: true);
                },
                tableData: _tableData,
                isLoading: _isLoading,
                onSelectPeriod: (date) => Navigator.of(context).pop(date),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
