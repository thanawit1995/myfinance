import 'dart:async';
import 'dart:convert';
import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/theme/vault_theme.dart';
import '../../../../core/widgets/adaptive_form_modal.dart';
import '../../../../core/widgets/app_icon_selector.dart';
import '../../../../core/widgets/category_icon_helper.dart';
import '../../../../l10n/app_localizations.dart';
import '../data/asset_search_service.dart';
import '../domain/market_price_config.dart';
import '../domain/portfolio_icon_helper.dart';
import '../../tax/domain/tax_saving_fund_classifier.dart';
import '../../../core/widgets/app_dropdown.dart';

class AssetFormDialog extends ConsumerStatefulWidget {
  final Asset? assetToEdit;
  final String? initialPortfolioId;
  final bool isBottomSheet;

  const AssetFormDialog({
    super.key,
    this.assetToEdit,
    this.initialPortfolioId,
    this.isBottomSheet = false,
  });

  static Future<bool?> show(
    BuildContext context, {
    Asset? assetToEdit,
    String? initialPortfolioId,
  }) {
    return showAdaptiveFormModal<bool>(
      context: context,
      builder: (context, isBottomSheet) => AssetFormDialog(
        assetToEdit: assetToEdit,
        initialPortfolioId: initialPortfolioId,
        isBottomSheet: isBottomSheet,
      ),
    );
  }

  @override
  ConsumerState<AssetFormDialog> createState() => _AssetFormDialogState();
}

class _AssetFormDialogState extends ConsumerState<AssetFormDialog> {
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _symbolController;
  late TextEditingController _nameController;
  late TextEditingController _marketController;
  late TextEditingController _noteController;
  late TextEditingController _couponRateController;
  late TextEditingController _priceSyncSymbolController;

  String _selectedChip = 'thai_stock'; // any assetType key OR 'others'
  String _selectedAssetType = 'thai_stock';
  String _selectedCurrency = 'THB';
  String? _selectedAccountId;
  String? _selectedPortfolioId;
  String? _selectedTaxDeductionType; // null = auto, 'none', 'rmf', 'thai_esg', 'thai_esgx', 'ssf'
  DateTime? _maturityDate;
  String _couponFrequency = 'semi_annually';
  String? _selectedIcon;
  PriceSyncMode _priceSyncMode = PriceSyncMode.auto;

  bool _isCustomOthersMode = false;
  bool _isMarketLocked = false;
  bool _showSearchDropdown = false;
  bool _isSearchingAssets = false;
  List<AssetSearchSuggestion> _searchSuggestions = const [];
  Timer? _searchDebounce;

  List<Account> _accounts = [];
  List<InvestmentPortfolio> _portfolios = [];
  bool _isLoadingInitialData = true;

  static const List<Map<String, String>> _assetTypes = [
    {'key': 'thai_stock', 'label': 'หุ้นไทย'},
    {'key': 'foreign_stock', 'label': 'หุ้นต่างประเทศ'},
    {'key': 'etf', 'label': 'ETF'},
    {'key': 'mutual_fund', 'label': 'กองทุนรวม'},
    {'key': 'crypto', 'label': 'คริปโตเคอร์เรนซี'},
    {'key': 'gold', 'label': 'ทองคำ'},
    {'key': 'bond', 'label': 'พันธบัตร / หุ้นกู้'},
  ];

  static const List<Map<String, String>> _typeChips = [
    {'key': 'thai_stock', 'emoji': '🇹🇭', 'label': 'หุ้นไทย'},
    {'key': 'foreign_stock', 'emoji': '🇺🇸', 'label': 'หุ้น ตปท.'},
    {'key': 'etf', 'emoji': '📊', 'label': 'ETF'},
    {'key': 'mutual_fund', 'emoji': '🏦', 'label': 'กองทุนรวม'},
    {'key': 'crypto', 'emoji': '🪙', 'label': 'คริปโต'},
    {'key': 'gold', 'emoji': '🥇', 'label': 'ทองคำ'},
    {'key': 'bond', 'emoji': '📜', 'label': 'พันธบัตร'},
    {'key': 'others', 'emoji': '✏️', 'label': 'อื่นๆ'},
  ];

  @override
  void initState() {
    super.initState();
    final a = widget.assetToEdit;
    _symbolController = TextEditingController(text: a?.symbol ?? '');
    _nameController = TextEditingController(text: a?.name ?? '');
    _marketController = TextEditingController(text: a?.market ?? '');
    _noteController = TextEditingController(text: a?.note ?? '');
    _couponRateController = TextEditingController();
    final syncConfig = AssetPriceSyncConfig.fromExtraDetailsJson(a?.extraDetailsJson);
    _priceSyncMode = syncConfig.mode;
    _priceSyncSymbolController = TextEditingController(text: syncConfig.customSymbol ?? '');

    if (a != null) {
      _selectedAssetType = a.assetType;
      _selectedCurrency = a.currencyCode;
      _selectedAccountId = a.defaultAccountId;
      _selectedPortfolioId = a.portfolioId;
      _selectedTaxDeductionType = TaxSavingFundClassifier.readExplicitType(a.extraDetailsJson);
      _selectedIcon = a.icon;
      if (a.extraDetailsJson != null && a.extraDetailsJson!.isNotEmpty) {
        try {
          final extra = jsonDecode(a.extraDetailsJson!) as Map<String, dynamic>;
          _couponRateController.text = extra['couponRate']?.toString() ?? '';
          if (extra['maturityDate'] != null) {
            _maturityDate = DateTime.tryParse(extra['maturityDate']);
          }
          _couponFrequency = extra['frequency'] ?? 'semi_annually';
          _isMarketLocked = extra['source'] == 'market';
        } catch (_) {}
      }
      _selectedChip = _isMarketLocked ? a.assetType : 'others';
      _isCustomOthersMode = !_isMarketLocked;
    } else {
      _selectedChip = 'thai_stock';
      _selectedAssetType = 'thai_stock';
      _selectedCurrency = 'THB';
      _searchSuggestions = AssetSearchService.searchPresets('', assetTypeFilter: 'thai_stock');
      if (widget.initialPortfolioId != null && widget.initialPortfolioId != '__unassigned__') {
        _selectedPortfolioId = widget.initialPortfolioId;
      }
    }

    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    try {
      final accounts = await ref.read(accountsDaoProvider).getActiveAccounts();
      final portfolios = await ref.read(investmentsDaoProvider).getAllPortfolios();
      if (!mounted) return;
      setState(() {
        _accounts = accounts;
        _portfolios = portfolios;
        if (_selectedAccountId == null && accounts.isNotEmpty) {
          _selectedAccountId = accounts.first.id;
        } else if (_selectedAccountId != null && !accounts.any((acc) => acc.id == _selectedAccountId)) {
          _selectedAccountId = accounts.isNotEmpty ? accounts.first.id : null;
        }

        if (_selectedPortfolioId != null && !_portfolios.any((p) => p.id == _selectedPortfolioId)) {
          _selectedPortfolioId = null;
        }
        _isLoadingInitialData = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _isLoadingInitialData = false);
      }
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _symbolController.dispose();
    _nameController.dispose();
    _marketController.dispose();
    _noteController.dispose();
    _couponRateController.dispose();
    _priceSyncSymbolController.dispose();
    super.dispose();
  }

  void _onChipSelected(String key) {
    _searchDebounce?.cancel();
    setState(() {
      _selectedChip = key;
      _showSearchDropdown = false;
      _isSearchingAssets = false;

      if (key == 'others') {
        if (_isMarketLocked) {
          _symbolController.clear();
          _nameController.clear();
          _marketController.clear();
          _priceSyncSymbolController.clear();
          _selectedIcon = null;
        }
        _isCustomOthersMode = true;
        _isMarketLocked = false;
        _priceSyncMode = PriceSyncMode.manual;
        _searchSuggestions = const [];
      } else {
        if (_isMarketLocked) {
          _symbolController.clear();
          _nameController.clear();
          _marketController.clear();
          _priceSyncSymbolController.clear();
          _selectedIcon = null;
        }
        _isCustomOthersMode = false;
        _isMarketLocked = false;
        _selectedAssetType = key;
        if (key == 'foreign_stock' || key == 'etf' || key == 'crypto') {
          _selectedCurrency = 'USD';
        } else {
          _selectedCurrency = 'THB';
        }
        _priceSyncMode = PriceSyncMode.auto;
        _searchSuggestions = AssetSearchService.searchPresets(
          _symbolController.text,
          assetTypeFilter: key,
        );
      }
    });

    if (key != 'others' && _symbolController.text.trim().length >= 2) {
      _onSymbolSearchChanged(_symbolController.text);
    }
  }

  void _clearLockedSelection() {
    _searchDebounce?.cancel();
    setState(() {
      _isMarketLocked = false;
      _showSearchDropdown = false;
      _isSearchingAssets = false;
      _symbolController.clear();
      _nameController.clear();
      _marketController.clear();
      _priceSyncSymbolController.clear();
      _selectedIcon = null;
      _priceSyncMode = PriceSyncMode.auto;
      _searchSuggestions = AssetSearchService.searchPresets(
        '',
        assetTypeFilter: _isCustomOthersMode ? null : _selectedChip,
      );
    });
  }

  void _onSymbolSearchChanged(String query) {
    if (widget.assetToEdit != null || _isCustomOthersMode || _isMarketLocked) {
      return;
    }

    _searchDebounce?.cancel();
    final trimmed = query.trim();
    final filter = _selectedChip;

    if (trimmed.isEmpty) {
      setState(() {
        _isSearchingAssets = false;
        _showSearchDropdown = false;
        _searchSuggestions = AssetSearchService.searchPresets('', assetTypeFilter: filter);
      });
      return;
    }

    setState(() {
      _isSearchingAssets = true;
      _showSearchDropdown = true;
      _searchSuggestions = AssetSearchService.searchPresets(trimmed, assetTypeFilter: filter);
    });

    _searchDebounce = Timer(const Duration(milliseconds: 350), () async {
      final results = await AssetSearchService.search(
        trimmed,
        assetTypeFilter: filter,
      );
      if (!mounted || _symbolController.text.trim() != trimmed || _isMarketLocked) return;
      setState(() {
        _isSearchingAssets = false;
        _showSearchDropdown = true;
        _searchSuggestions = results;
      });
    });
  }

  void _applySuggestion(AssetSearchSuggestion s) {
    _searchDebounce?.cancel();
    FocusScope.of(context).unfocus();
    setState(() {
      _symbolController.text = s.symbol;
      _nameController.text = s.displayName;
      _selectedChip = s.assetType;
      _selectedAssetType = s.assetType;
      _marketController.text = s.market;
      _selectedCurrency = s.currencyCode;
      _priceSyncMode = s.priceSyncMode;
      _priceSyncSymbolController.text = s.priceSyncSymbol ?? '';
      _selectedIcon = s.iconKey;
      _showSearchDropdown = false;
      _isSearchingAssets = false;
      _isCustomOthersMode = false;
      _isMarketLocked = true;
    });
  }

  String _assetTypeLabel(String typeKey) {
    for (final t in _assetTypes) {
      if (t['key'] == typeKey) return t['label']!;
    }
    return typeKey;
  }

  String _syncSummaryLabel() {
    final sym = _priceSyncSymbolController.text.trim().toUpperCase();
    switch (_priceSyncMode) {
      case PriceSyncMode.yahoo:
        return sym.isNotEmpty ? 'Yahoo ($sym)' : 'Yahoo';
      case PriceSyncMode.thaiMutualFund:
        return sym.isNotEmpty ? 'NAV ($sym)' : 'NAV';
      case PriceSyncMode.binance:
        return sym.isNotEmpty ? 'Binance ($sym)' : 'Binance';
      case PriceSyncMode.goldTh965:
        return 'ทอง 96.5%';
      case PriceSyncMode.goldSpotUsd:
        return 'Gold Spot';
      case PriceSyncMode.manual:
        return 'กำหนดเอง';
      case PriceSyncMode.auto:
        return sym.isNotEmpty ? 'Auto ($sym)' : 'Auto';
    }
  }

  Future<void> _pickIcon() async {
    final chosen = await AppIconSelector.show(context, currentIcon: _selectedIcon);
    if (chosen != null) {
      setState(() => _selectedIcon = chosen);
    }
  }

  Widget _buildTappableIconBox({
    required Color accent,
    required bool isDark,
    required Color surface,
    double size = 54,
  }) {
    return InkWell(
      onTap: _pickIcon,
      borderRadius: BorderRadius.circular(14),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: isDark ? 0.18 : 0.12),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: accent.withValues(alpha: isDark ? 0.55 : 0.4),
                width: 1.0,
              ),
            ),
            child: Center(
              child: _selectedIcon != null
                  ? CategoryIconHelper.buildIconWidget(
                      _selectedIcon,
                      size: size * 0.65,
                      color: accent,
                    )
                  : Icon(
                      Icons.pie_chart,
                      size: size * 0.5,
                      color: accent,
                    ),
            ),
          ),
          Positioned(
            right: -4,
            bottom: -4,
            child: Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: accent,
                shape: BoxShape.circle,
                border: Border.all(color: surface, width: 1.5),
              ),
              child: Icon(
                Icons.edit_rounded,
                size: 11,
                color: isDark ? const Color(0xFF161311) : Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedAccountId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('กรุณาเลือกบัญชีที่ถือครองสินทรัพย์นี้')),
      );
      return;
    }

    final now = DateTime.now();
    final Map<String, dynamic> baseExtraMap = {};
    if (widget.assetToEdit?.extraDetailsJson != null &&
        widget.assetToEdit!.extraDetailsJson!.isNotEmpty) {
      try {
        final existing = jsonDecode(widget.assetToEdit!.extraDetailsJson!);
        if (existing is Map<String, dynamic>) {
          baseExtraMap.addAll(existing);
        }
      } catch (_) {}
    }

    if (_selectedAssetType == 'bond') {
      baseExtraMap['couponRate'] = _couponRateController.text.trim();
      baseExtraMap['maturityDate'] = _maturityDate?.toIso8601String();
      baseExtraMap['frequency'] = _couponFrequency;
    }
    baseExtraMap['source'] = _isMarketLocked ? 'market' : 'custom';

    final customSyncSymbol = _priceSyncSymbolController.text.trim().toUpperCase();
    var extraJson = AssetPriceSyncConfig.mergeIntoExtraDetailsJson(
      jsonEncode(baseExtraMap),
      AssetPriceSyncConfig(
        mode: _priceSyncMode,
        customSymbol: customSyncSymbol.isEmpty ? null : customSyncSymbol,
      ),
    );
    extraJson = TaxSavingFundClassifier.mergeTaxDeductionTypeIntoExtraJson(
      extraJson,
      _selectedAssetType == 'mutual_fund' ? _selectedTaxDeductionType : null,
    );

    final invDao = ref.read(investmentsDaoProvider);
    final normalizedSymbol = _symbolController.text.trim().toUpperCase();
    final resolvedIcon = (_selectedIcon != null && _selectedIcon!.isNotEmpty)
        ? _selectedIcon
        : 'ticker:$normalizedSymbol';

    if (widget.assetToEdit == null) {
      // Create
      await invDao.createAsset(
        AssetsCompanion.insert(
          id: const Uuid().v4(),
          symbol: normalizedSymbol,
          name: _nameController.text.trim(),
          assetType: _selectedAssetType,
          currencyCode: _selectedCurrency,
          defaultAccountId: _selectedAccountId!,
          icon: Value(resolvedIcon),
          portfolioId: Value(_selectedPortfolioId),
          market: Value(_marketController.text.trim().isEmpty ? null : _marketController.text.trim()),
          note: Value(_noteController.text.trim().isEmpty ? null : _noteController.text.trim()),
          extraDetailsJson: Value(extraJson),
          createdAt: now,
          updatedAt: now,
        ),
      );
    } else {
      // Update
      await invDao.updateAsset(
        AssetsCompanion(
          id: Value(widget.assetToEdit!.id),
          symbol: Value(normalizedSymbol),
          name: Value(_nameController.text.trim()),
          assetType: Value(_selectedAssetType),
          currencyCode: Value(_selectedCurrency),
          defaultAccountId: Value(_selectedAccountId!),
          icon: Value(resolvedIcon),
          portfolioId: Value(_selectedPortfolioId),
          market: Value(_marketController.text.trim().isEmpty ? null : _marketController.text.trim()),
          note: Value(_noteController.text.trim().isEmpty ? null : _noteController.text.trim()),
          extraDetailsJson: Value(extraJson),
          updatedAt: Value(now),
        ),
      );
    }

    if (mounted) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.assetToEdit != null;
    final isDark = VaultTheme.isDark(context);
    final surface = VaultTheme.surface(context);
    final surfaceSubtle = VaultTheme.surfaceSubtle(context);
    final border = VaultTheme.border(context);
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final accent = VaultTheme.accent(context);

    final bool showEditableMarketFields = _isCustomOthersMode && !_isMarketLocked;

    return AdaptiveFormModalShell(
      isBottomSheet: widget.isBottomSheet,
      title: isEditing ? 'แก้ไขข้อมูลสินทรัพย์' : 'เพิ่มสินทรัพย์ใหม่',
      leadingIcon: Icons.candlestick_chart_rounded,
      accentColor: accent,
      maxDialogWidth: 560,
      maxHeightFraction: 0.90,
      body: _isLoadingInitialData
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 40),
              child: Center(child: CircularProgressIndicator(color: accent)),
            )
          : Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                          // 0. Compact Emoji Type Chips (when creating new asset)
                          if (!isEditing) ...[
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: _typeChips.map((chip) {
                                final key = chip['key']!;
                                final emoji = chip['emoji']!;
                                final label = chip['label']!;
                                final isSelected = _selectedChip == key;
                                return Material(
                                  color: isSelected ? accent : surface,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(18),
                                    side: BorderSide(
                                      color: isSelected
                                          ? accent
                                          : border.withValues(alpha: isDark ? 0.55 : 0.75),
                                      width: isSelected ? 1.2 : 0.85,
                                    ),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: InkWell(
                                    onTap: () => _onChipSelected(key),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(emoji, style: const TextStyle(fontSize: 13)),
                                          const SizedBox(width: 5),
                                          Text(
                                            label,
                                            style: TextStyle(
                                              fontFamily: VaultTheme.fontFamily,
                                              fontSize: 12.5,
                                              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                                              color: isSelected
                                                  ? (isDark ? const Color(0xFF161311) : Colors.white)
                                                  : primaryText,
                                              height: 1.2,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 14),
                          ],

                          // 1A. Sleek Summary Card for locked market-selected assets
                          if (_isMarketLocked) ...[
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: surface,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: border.withValues(alpha: isDark ? 0.6 : 0.8),
                                ),
                              ),
                              child: Row(
                                children: [
                                  _buildTappableIconBox(
                                    accent: accent,
                                    isDark: isDark,
                                    surface: surface,
                                    size: 54,
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _symbolController.text.trim().toUpperCase(),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: VaultTheme.fontFamily,
                                            fontSize: 16.5,
                                            fontWeight: FontWeight.w800,
                                            color: primaryText,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          _nameController.text.trim(),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: VaultTheme.fontFamily,
                                            fontSize: 13,
                                            fontWeight: FontWeight.w500,
                                            color: primaryText.withValues(alpha: 0.88),
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          [
                                            _assetTypeLabel(_selectedAssetType),
                                            if (_marketController.text.trim().isNotEmpty)
                                              _marketController.text.trim(),
                                            _selectedCurrency,
                                            _syncSummaryLabel(),
                                          ].join(' • '),
                                          maxLines: 2,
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
                                  if (!isEditing) ...[
                                    const SizedBox(width: 4),
                                    IconButton(
                                      tooltip: 'เปลี่ยนสินทรัพย์',
                                      icon: Icon(Icons.close_rounded, color: secondaryText),
                                      onPressed: _clearLockedSelection,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],

                          // 1B. Search-as-Symbol input (market mode before selection)
                          if (!isEditing && !_isCustomOthersMode && !_isMarketLocked) ...[
                            TextFormField(
                              controller: _symbolController,
                              onChanged: _onSymbolSearchChanged,
                              textCapitalization: TextCapitalization.characters,
                              style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 14),
                              decoration: AdaptiveFormModalShell.inputDecoration(
                                context,
                                labelText: 'ค้นหา / สัญลักษณ์ (Symbol) *',
                                hintText: 'พิมพ์ค้นหา เช่น BDMS, NVDA, VOO, BTC...',
                                prefixIcon: Icon(Icons.search_rounded, color: accent),
                                suffixIcon: _isSearchingAssets
                                    ? const Padding(
                                        padding: EdgeInsets.all(12),
                                        child: SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(strokeWidth: 2),
                                        ),
                                      )
                                    : (_symbolController.text.isNotEmpty
                                        ? IconButton(
                                            icon: Icon(Icons.close_rounded, color: secondaryText),
                                            onPressed: _clearLockedSelection,
                                          )
                                        : null),
                              ),
                              validator: (val) =>
                                  val == null || val.trim().isEmpty ? 'กรุณาค้นหาและเลือกสินทรัพย์' : null,
                            ),

                            if (!_showSearchDropdown && _searchSuggestions.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              SizedBox(
                                height: 42,
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  itemCount: _searchSuggestions.length,
                                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                                  itemBuilder: (ctx, i) {
                                    final item = _searchSuggestions[i];
                                    return InkWell(
                                      onTap: () => _applySuggestion(item),
                                      borderRadius: BorderRadius.circular(10),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: surface,
                                          borderRadius: BorderRadius.circular(10),
                                          border: Border.all(color: border.withValues(alpha: 0.7)),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            CategoryIconHelper.buildIconWidget(item.iconKey, size: 22),
                                            const SizedBox(width: 6),
                                            Text(
                                              item.symbol,
                                              style: TextStyle(
                                                fontFamily: VaultTheme.fontFamily,
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w700,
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
                            ],

                            if (_showSearchDropdown) ...[
                              const SizedBox(height: 6),
                              Container(
                                constraints: const BoxConstraints(maxHeight: 240),
                                decoration: BoxDecoration(
                                  color: surface,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: accent.withValues(alpha: 0.45)),
                                ),
                                child: _searchSuggestions.isEmpty
                                    ? Padding(
                                        padding: const EdgeInsets.all(14),
                                        child: Text(
                                          _isSearchingAssets
                                              ? 'กำลังค้นหา...'
                                              : 'ไม่พบในหมวดนี้ — แตะ "✏️ อื่นๆ" ด้านบนเพื่อสร้างเอง',
                                          style: TextStyle(fontSize: 12.5, color: secondaryText),
                                        ),
                                      )
                                    : ListView.separated(
                                        shrinkWrap: true,
                                        itemCount: _searchSuggestions.length,
                                        separatorBuilder: (_, _) =>
                                            Divider(height: 1, color: border.withValues(alpha: 0.4)),
                                        itemBuilder: (ctx, i) {
                                          final item = _searchSuggestions[i];
                                          return ListTile(
                                            dense: true,
                                            leading: CategoryIconHelper.buildIconWidget(item.iconKey, size: 32),
                                            title: Text(
                                              '${item.symbol} • ${item.displayName}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontFamily: VaultTheme.fontFamily,
                                                fontSize: 13,
                                                fontWeight: FontWeight.w600,
                                                color: primaryText,
                                              ),
                                            ),
                                            subtitle: Text(
                                              '${item.market} • ${item.currencyCode}',
                                              style: TextStyle(fontSize: 11.5, color: secondaryText),
                                            ),
                                            trailing: Icon(Icons.bolt_rounded, size: 18, color: accent),
                                            onTap: () => _applySuggestion(item),
                                          );
                                        },
                                      ),
                              ),
                            ],
                            const SizedBox(height: 16),
                          ],

                          // 1C. Full Custom Fields (only for "อื่นๆ" or editing custom offline assets)
                          if (showEditableMarketFields) ...[
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                _buildTappableIconBox(
                                  accent: accent,
                                  isDark: isDark,
                                  surface: surface,
                                  size: 50,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: TextFormField(
                                    controller: _symbolController,
                                    textCapitalization: TextCapitalization.characters,
                                    style: TextStyle(
                                      fontFamily: VaultTheme.fontFamily,
                                      color: primaryText,
                                      fontSize: 14,
                                    ),
                                    decoration: AdaptiveFormModalShell.inputDecoration(
                                      context,
                                      labelText: 'สัญลักษณ์ / ตัวย่อ *',
                                      hintText: 'เช่น ออมทรัพย์สหกรณ์, หุ้นนอกตลาด',
                                    ),
                                    validator: (val) =>
                                        val == null || val.trim().isEmpty ? 'กรุณาระบุสัญลักษณ์' : null,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _nameController,
                              style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 14),
                              decoration: AdaptiveFormModalShell.inputDecoration(
                                context,
                                labelText: 'ชื่อเต็มของสินทรัพย์ *',
                                hintText: 'เช่น หุ้นสหกรณ์ออมทรัพย์ รพ.',
                              ),
                              validator: (val) =>
                                  val == null || val.trim().isEmpty ? 'กรุณาระบุชื่อสินทรัพย์' : null,
                            ),
                            const SizedBox(height: 12),
                            AppDropdownFormField<String>(
                              isExpanded: true,
                              dropdownColor: surface,
                              style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 14),
                              decoration: AdaptiveFormModalShell.inputDecoration(
                                context,
                                labelText: 'ประเภทสินทรัพย์',
                              ),
                              value: _selectedAssetType,
                              items: _assetTypes
                                  .map((t) => DropdownMenuItem(
                                        value: t['key'],
                                        child: Text(t['label']!, overflow: TextOverflow.ellipsis),
                                      ))
                                  .toList(),
                              onChanged: (val) {
                                if (val != null) {
                                  setState(() {
                                    _selectedAssetType = val;
                                    if (val == 'foreign_stock' || val == 'etf' || val == 'crypto') {
                                      _selectedCurrency = 'USD';
                                    } else if (val == 'thai_stock' || val == 'mutual_fund' || val == 'gold') {
                                      _selectedCurrency = 'THB';
                                    }
                                  });
                                }
                              },
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  flex: 2,
                                  child: AppDropdownFormField<String>(
                                    isExpanded: true,
                                    dropdownColor: surface,
                                    style: TextStyle(
                                      fontFamily: VaultTheme.fontFamily,
                                      color: primaryText,
                                      fontSize: 14,
                                    ),
                                    decoration: AdaptiveFormModalShell.inputDecoration(
                                      context,
                                      labelText: 'สกุลเงิน',
                                    ),
                                    value: _selectedCurrency,
                                    items: const [
                                      DropdownMenuItem(value: 'THB', child: Text('THB (฿)')),
                                      DropdownMenuItem(value: 'USD', child: Text('USD (\$)')),
                                    ],
                                    onChanged: (val) {
                                      if (val != null) setState(() => _selectedCurrency = val);
                                    },
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  flex: 3,
                                  child: TextFormField(
                                    controller: _marketController,
                                    style: TextStyle(
                                      fontFamily: VaultTheme.fontFamily,
                                      color: primaryText,
                                      fontSize: 14,
                                    ),
                                    decoration: AdaptiveFormModalShell.inputDecoration(
                                      context,
                                      labelText: 'ตลาด / Exchange',
                                      hintText: 'เช่น SET, นอกตลาด',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                          ],

                          // 2. Default Holding Account (user always chooses)
                          AppDropdownFormField<String>(
                            isExpanded: true,
                            dropdownColor: surface,
                            style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 14),
                            decoration: AdaptiveFormModalShell.inputDecoration(
                              context,
                              labelText: 'บัญชีที่ถือครอง *',
                            ),
                            initialValue: _selectedAccountId,
                            items: _accounts.map((a) {
                              return DropdownMenuItem(
                                value: a.id,
                                child: Text(
                                  '${a.name} (${a.currencyCode}) [${a.isDomestic ? "ไทย" : "ต่างประเทศ"}]',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              );
                            }).toList(),
                            onChanged: (val) => setState(() => _selectedAccountId = val),
                          ),
                          const SizedBox(height: 12),

                          // 3. Portfolio Grouping (shows custom portfolio icon!)
                          AppDropdownFormField<String?>(
                            isExpanded: true,
                            dropdownColor: surface,
                            style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 14),
                            decoration: AdaptiveFormModalShell.inputDecoration(
                              context,
                              labelText: 'จัดเข้าพอร์ตลงทุน (Portfolio)',
                              hintText: 'ไม่ระบุพอร์ต (ค่าเริ่มต้น)',
                              prefixIcon: Icon(Icons.pie_chart_outline_rounded, color: accent),
                            ),
                            initialValue: _selectedPortfolioId,
                            items: [
                              DropdownMenuItem<String?>(
                                value: null,
                                child: Text(
                                  'ไม่จัดเข้าพอร์ต (ทั่วไป)',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText),
                                ),
                              ),
                              ..._portfolios.map((p) {
                                return DropdownMenuItem<String?>(
                                  value: p.id,
                                  child: Row(
                                    children: [
                                      PortfolioIconHelper.buildPortfolioIcon(
                                        p.color,
                                        size: 20,
                                        fallbackColor: accent,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          p.name,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: VaultTheme.fontFamily,
                                            fontWeight: FontWeight.w600,
                                            color: primaryText,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }),
                            ],
                            onChanged: (val) => setState(() => _selectedPortfolioId = val),
                          ),
                          const SizedBox(height: 12),

                          // Tax Deduction Eligibility (for mutual funds)
                          if (_selectedAssetType == 'mutual_fund') ...[
                            Builder(
                              builder: (context) {
                                final l10n = AppLocalizations.of(context)!;
                                final isThai = Localizations.localeOf(context).languageCode == 'th';
                                final detected = TaxSavingFundClassifier.detectFromMetadata(
                                  assetType: _selectedAssetType,
                                  symbol: _symbolController.text,
                                  name: _nameController.text,
                                  note: _noteController.text,
                                );
                                final detectedText = detected != null
                                    ? l10n.assetTaxDeductionDetected(
                                        TaxSavingFundClassifier.labelForCode(detected, isThai: isThai),
                                      )
                                    : l10n.assetTaxDeductionDetectedNone;
                                final detectedColor = detected != null
                                    ? VaultTheme.positive(context)
                                    : secondaryText;

                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    AppDropdownFormField<String?>(
                                      key: const Key('asset_tax_deduction_dropdown'),
                                      isExpanded: true,
                                      dropdownColor: surface,
                                      style: TextStyle(
                                        fontFamily: VaultTheme.fontFamily,
                                        color: primaryText,
                                        fontSize: 14,
                                      ),
                                      decoration: AdaptiveFormModalShell.inputDecoration(
                                        context,
                                        labelText: l10n.assetTaxDeductionLabel,
                                        prefixIcon: Icon(Icons.savings_outlined, color: accent),
                                      ),
                                      initialValue: _selectedTaxDeductionType,
                                      items: [
                                        DropdownMenuItem<String?>(
                                          value: null,
                                          child: Text(l10n.assetTaxDeductionAuto, overflow: TextOverflow.ellipsis),
                                        ),
                                        DropdownMenuItem<String?>(
                                          value: TaxSavingFundClassifier.codeRmf,
                                          child: Text(l10n.assetTaxDeductionRmf, overflow: TextOverflow.ellipsis),
                                        ),
                                        DropdownMenuItem<String?>(
                                          value: TaxSavingFundClassifier.codeThaiEsg,
                                          child: Text(l10n.assetTaxDeductionThaiEsg, overflow: TextOverflow.ellipsis),
                                        ),
                                        DropdownMenuItem<String?>(
                                          value: TaxSavingFundClassifier.codeThaiEsgx,
                                          child: Text(l10n.assetTaxDeductionThaiEsgx, overflow: TextOverflow.ellipsis),
                                        ),
                                        DropdownMenuItem<String?>(
                                          value: TaxSavingFundClassifier.codeSsf,
                                          child: Text(l10n.assetTaxDeductionSsf, overflow: TextOverflow.ellipsis),
                                        ),
                                        DropdownMenuItem<String?>(
                                          value: TaxSavingFundClassifier.codeNone,
                                          child: Text(l10n.assetTaxDeductionNone, overflow: TextOverflow.ellipsis),
                                        ),
                                      ],
                                      onChanged: (val) => setState(() => _selectedTaxDeductionType = val),
                                    ),
                                    if (_selectedTaxDeductionType == null) ...[
                                      const SizedBox(height: 5),
                                      Padding(
                                        padding: const EdgeInsets.only(left: 4),
                                        child: Text(
                                          detectedText,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: VaultTheme.fontFamily,
                                            fontSize: 12,
                                            fontWeight: detected != null ? FontWeight.w600 : FontWeight.normal,
                                            color: detectedColor,
                                          ),
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 12),
                                  ],
                                );
                              },
                            ),
                          ],

                          // Bond fields (only when editable custom bond)
                          if (showEditableMarketFields && _selectedAssetType == 'bond') ...[
                            TextFormField(
                              controller: _couponRateController,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
                              ],
                              style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 14),
                              decoration: AdaptiveFormModalShell.inputDecoration(
                                context,
                                labelText: 'อัตราดอกเบี้ยหน้าตั๋ว (% ต่อปี)',
                                hintText: 'เช่น 3.5',
                              ),
                            ),
                            const SizedBox(height: 12),
                            InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () async {
                                final picked = await showDatePicker(
                                  context: context,
                                  initialDate: _maturityDate ?? DateTime.now().add(const Duration(days: 365)),
                                  firstDate: DateTime(2020),
                                  lastDate: DateTime(2050),
                                );
                                if (picked != null) {
                                  setState(() => _maturityDate = picked);
                                }
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                                decoration: BoxDecoration(
                                  color: surfaceSubtle.withValues(alpha: isDark ? 0.50 : 0.45),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: border.withValues(alpha: 0.75), width: 0.8),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        _maturityDate == null
                                            ? 'วันครบกำหนดไถ่ถอน (แตะเพื่อเลือก)'
                                            : 'วันครบกำหนด: ${_maturityDate!.day}/${_maturityDate!.month}/${_maturityDate!.year}',
                                        style: TextStyle(
                                          fontFamily: VaultTheme.fontFamily,
                                          color: primaryText,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                    ),
                                    Icon(Icons.calendar_today, size: 18, color: accent),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],

                          // Price Sync Settings (only when editable custom "อื่นๆ")
                          if (showEditableMarketFields) ...[
                            Builder(
                              builder: (context) {
                                final l10n = AppLocalizations.of(context)!;
                                String modeLabel(PriceSyncMode mode) {
                                  switch (mode) {
                                    case PriceSyncMode.auto:
                                      return l10n.priceSyncModeAuto;
                                    case PriceSyncMode.yahoo:
                                      return l10n.priceSyncModeYahoo;
                                    case PriceSyncMode.thaiMutualFund:
                                      return l10n.priceSyncModeThaiMutualFund;
                                    case PriceSyncMode.goldSpotUsd:
                                      return l10n.priceSyncModeGoldSpotUsd;
                                    case PriceSyncMode.goldTh965:
                                      return l10n.priceSyncModeGoldTh965;
                                    case PriceSyncMode.binance:
                                      return l10n.priceSyncModeBinance;
                                    case PriceSyncMode.manual:
                                      return l10n.priceSyncModeManual;
                                  }
                                }

                                final showCustomSymbol = _priceSyncMode == PriceSyncMode.auto ||
                                    _priceSyncMode == PriceSyncMode.yahoo ||
                                    _priceSyncMode == PriceSyncMode.thaiMutualFund ||
                                    _priceSyncMode == PriceSyncMode.binance;

                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    AppDropdownFormField<PriceSyncMode>(
                                      isExpanded: true,
                                      dropdownColor: surface,
                                      style: TextStyle(
                                        fontFamily: VaultTheme.fontFamily,
                                        color: primaryText,
                                        fontSize: 14,
                                      ),
                                      decoration: AdaptiveFormModalShell.inputDecoration(
                                        context,
                                        labelText: l10n.priceSyncModeLabel,
                                      ),
                                      value: _priceSyncMode,
                                      items: PriceSyncMode.values
                                          .map(
                                            (m) => DropdownMenuItem<PriceSyncMode>(
                                              value: m,
                                              child: Text(
                                                modeLabel(m),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          )
                                          .toList(),
                                      onChanged: (val) {
                                        if (val != null) {
                                          setState(() => _priceSyncMode = val);
                                        }
                                      },
                                    ),
                                    if (showCustomSymbol) ...[
                                      const SizedBox(height: 12),
                                      TextFormField(
                                        controller: _priceSyncSymbolController,
                                        textCapitalization: TextCapitalization.characters,
                                        style: TextStyle(
                                          fontFamily: VaultTheme.fontFamily,
                                          color: primaryText,
                                          fontSize: 14,
                                        ),
                                        decoration: AdaptiveFormModalShell.inputDecoration(
                                          context,
                                          labelText: l10n.priceSyncSymbolLabel,
                                          hintText: l10n.priceSyncSymbolHint,
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 12),
                                  ],
                                );
                              },
                            ),
                          ],

                          // 4. Note (always editable)
                          TextFormField(
                            controller: _noteController,
                            style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 14),
                            decoration: AdaptiveFormModalShell.inputDecoration(
                              context,
                              labelText: 'บันทึกช่วยจำ (Note)',
                              hintText: 'เช่น พอร์ตระยะยาวปันผล',
                            ),
                          ),
                        ],
                      ),
                    ),
      footer: _isLoadingInitialData
          ? null
          : SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: isDark ? const Color(0xFF161311) : Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _submit,
                child: Text(
                  isEditing ? 'บันทึกการแก้ไข' : 'บันทึกสินทรัพย์',
                  style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold),
                ),
              ),
            ),
    );
  }
}
