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
import '../../../core/widgets/app_dropdown.dart';

class AssetFormDialog extends ConsumerStatefulWidget {
  final Asset? assetToEdit;
  final String? initialPortfolioId;

  const AssetFormDialog({
    super.key,
    this.assetToEdit,
    this.initialPortfolioId,
  });

  static Future<bool?> show(
    BuildContext context, {
    Asset? assetToEdit,
    String? initialPortfolioId,
  }) {
    return Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) => AssetFormDialog(
          assetToEdit: assetToEdit,
          initialPortfolioId: initialPortfolioId,
        ),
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
  final TextEditingController _assetSearchController = TextEditingController();

  String _selectedAssetType = 'thai_stock';
  String _selectedCurrency = 'THB';
  String? _selectedAccountId;
  String? _selectedPortfolioId;
  DateTime? _maturityDate;
  String _couponFrequency = 'semi_annually';
  String? _selectedIcon;
  PriceSyncMode _priceSyncMode = PriceSyncMode.auto;

  List<Account> _accounts = [];
  List<InvestmentPortfolio> _portfolios = [];
  bool _isLoadingInitialData = true;
  List<AssetSearchSuggestion> _searchSuggestions = AssetSearchService.popularPresets;
  bool _isSearchingAssets = false;
  Timer? _searchDebounce;

  final _assetTypes = [
    {'key': 'thai_stock', 'label': 'หุ้นไทย'},
    {'key': 'foreign_stock', 'label': 'หุ้นต่างประเทศ'},
    {'key': 'etf', 'label': 'ETF'},
    {'key': 'mutual_fund', 'label': 'กองทุนรวม'},
    {'key': 'crypto', 'label': 'คริปโตเคอร์เรนซี'},
    {'key': 'gold', 'label': 'ทองคำ'},
    {'key': 'bond', 'label': 'พันธบัตร / หุ้นกู้'},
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
      _selectedIcon = a.icon;
      if (a.extraDetailsJson != null && a.extraDetailsJson!.isNotEmpty) {
        try {
          final extra = jsonDecode(a.extraDetailsJson!) as Map<String, dynamic>;
          _couponRateController.text = extra['couponRate']?.toString() ?? '';
          if (extra['maturityDate'] != null) {
            _maturityDate = DateTime.tryParse(extra['maturityDate']);
          }
          _couponFrequency = extra['frequency'] ?? 'semi_annually';
        } catch (_) {}
      }
    } else {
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
    _assetSearchController.dispose();
    _symbolController.dispose();
    _nameController.dispose();
    _marketController.dispose();
    _noteController.dispose();
    _couponRateController.dispose();
    _priceSyncSymbolController.dispose();
    super.dispose();
  }

  void _onAssetSearchChanged(String query) {
    _searchDebounce?.cancel();
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _isSearchingAssets = false;
        _searchSuggestions = AssetSearchService.popularPresets;
      });
      return;
    }

    setState(() {
      _isSearchingAssets = true;
      _searchSuggestions = AssetSearchService.searchPresets(trimmed);
    });

    _searchDebounce = Timer(const Duration(milliseconds: 350), () async {
      final results = await AssetSearchService.search(trimmed);
      if (!mounted || _assetSearchController.text.trim() != trimmed) return;
      setState(() {
        _isSearchingAssets = false;
        _searchSuggestions = results;
      });
    });
  }

  void _applySuggestion(AssetSearchSuggestion s) {
    setState(() {
      _symbolController.text = s.symbol;
      _nameController.text = s.displayName;
      _selectedAssetType = s.assetType;
      _marketController.text = s.market;
      _selectedCurrency = s.currencyCode;
      _priceSyncMode = s.priceSyncMode;
      _priceSyncSymbolController.text = s.priceSyncSymbol ?? '';
      _selectedIcon = s.iconKey;
    });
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
    String? baseExtraJson;
    if (_selectedAssetType == 'bond') {
      baseExtraJson = jsonEncode({
        'couponRate': _couponRateController.text.trim(),
        'maturityDate': _maturityDate?.toIso8601String(),
        'frequency': _couponFrequency,
      });
    }
    final customSyncSymbol = _priceSyncSymbolController.text.trim().toUpperCase();
    final extraJson = AssetPriceSyncConfig.mergeIntoExtraDetailsJson(
      baseExtraJson,
      AssetPriceSyncConfig(
        mode: _priceSyncMode,
        customSymbol: customSyncSymbol.isEmpty ? null : customSyncSymbol,
      ),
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
          symbol: Value(_symbolController.text.trim().toUpperCase()),
          name: Value(_nameController.text.trim()),
          assetType: Value(_selectedAssetType),
          currencyCode: Value(_selectedCurrency),
          defaultAccountId: Value(_selectedAccountId!),
          icon: Value(_selectedIcon),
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
    final bg = VaultTheme.background(context);
    final surface = VaultTheme.surface(context);
    final surfaceSubtle = VaultTheme.surfaceSubtle(context);
    final border = VaultTheme.border(context);
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final accent = VaultTheme.accent(context);
    final hairline = Divider(
      height: 1,
      thickness: 0.6,
      color: border.withValues(alpha: isDark ? 0.45 : 0.7),
    );

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: surface,
        foregroundColor: primaryText,
        title: Text(
          isEditing ? 'แก้ไขข้อมูลสินทรัพย์' : 'เพิ่มสินทรัพย์ใหม่',
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: primaryText,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: hairline,
        ),
      ),
      body: _isLoadingInitialData
          ? Center(child: CircularProgressIndicator(color: accent))
          : SafeArea(
              top: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (!isEditing) ...[
                            Text(
                              'ค้นหาอัตโนมัติ (หุ้นไทย / หุ้น US / ETF / คริปโต / ทอง)',
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: secondaryText,
                              ),
                            ),
                            const SizedBox(height: 8),
                            TextField(
                              controller: _assetSearchController,
                              onChanged: _onAssetSearchChanged,
                              style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 14),
                              decoration: AdaptiveFormModalShell.inputDecoration(
                                context,
                                labelText: 'ค้นหาสินทรัพย์ (Stock / ETF / Crypto)',
                                hintText: 'พิมพ์ชื่อหรือตัวย่อ เช่น BDMS, NVDA, VOO, BTC...',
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
                                    : (_assetSearchController.text.isNotEmpty
                                        ? IconButton(
                                            icon: Icon(Icons.close_rounded, color: secondaryText),
                                            onPressed: () {
                                              _assetSearchController.clear();
                                              _onAssetSearchChanged('');
                                            },
                                          )
                                        : null),
                              ),
                            ),
                            const SizedBox(height: 8),
                            if (_assetSearchController.text.trim().isEmpty)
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
                              )
                            else if (_searchSuggestions.isNotEmpty)
                              Container(
                                constraints: const BoxConstraints(maxHeight: 220),
                                decoration: BoxDecoration(
                                  color: surface,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: border.withValues(alpha: 0.7)),
                                ),
                                child: ListView.separated(
                                  shrinkWrap: true,
                                  itemCount: _searchSuggestions.length,
                                  separatorBuilder: (_, _) => Divider(height: 1, color: border.withValues(alpha: 0.4)),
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
                            const SizedBox(height: 16),
                          ],

                          // Icon Selector & Info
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
                                  width: 52,
                                  height: 52,
                                  decoration: BoxDecoration(
                                    color: accent.withValues(alpha: isDark ? 0.18 : 0.12),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: accent.withValues(alpha: isDark ? 0.6 : 0.45),
                                      width: 1.0,
                                    ),
                                  ),
                                  child: Center(
                                    child: _selectedIcon != null
                                        ? CategoryIconHelper.buildIconWidget(
                                            _selectedIcon,
                                            size: 26,
                                            color: accent,
                                          )
                                        : Icon(
                                            Icons.pie_chart,
                                            size: 26,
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
                                      'ไอคอนสินทรัพย์',
                                      style: TextStyle(
                                        fontFamily: VaultTheme.fontFamily,
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold,
                                        color: primaryText,
                                      ),
                                    ),
                                    Text(
                                      'แตะที่กล่องเพื่อเลือกไอคอนที่ต้องการ',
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

                          // 1. Symbol & Name
                          TextFormField(
                            controller: _symbolController,
                            style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 14),
                            decoration: AdaptiveFormModalShell.inputDecoration(
                              context,
                              labelText: 'สัญลักษณ์ / ตัวย่อ (Symbol) *',
                              hintText: 'เช่น PTT, VOO, BTC, ทองแท่ง 96.5%',
                            ),
                            validator: (val) => val == null || val.trim().isEmpty ? 'กรุณาระบุสัญลักษณ์' : null,
                          ),
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _nameController,
                            style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 14),
                            decoration: AdaptiveFormModalShell.inputDecoration(
                              context,
                              labelText: 'ชื่อเต็มของสินทรัพย์ *',
                              hintText: 'เช่น บริษัท ปตท. จำกัด (มหาชน)',
                            ),
                            validator: (val) => val == null || val.trim().isEmpty ? 'กรุณาระบุชื่อสินทรัพย์' : null,
                          ),
                          const SizedBox(height: 12),

                          // 2. Asset Type Dropdown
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
                                  if (val == 'foreign_stock' || val == 'etf') {
                                    _selectedCurrency = 'USD';
                                  } else if (val == 'thai_stock' || val == 'mutual_fund' || val == 'gold') {
                                    _selectedCurrency = 'THB';
                                  }
                                });
                              }
                            },
                          ),
                          const SizedBox(height: 12),

                          // 3. Currency & Market
                          Row(
                            children: [
                              Expanded(
                                flex: 2,
                                child: AppDropdownFormField<String>(
                                  isExpanded: true,
                                  dropdownColor: surface,
                                  style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 14),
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
                                  style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 14),
                                  decoration: AdaptiveFormModalShell.inputDecoration(
                                    context,
                                    labelText: 'ตลาด / Exchange',
                                    hintText: 'เช่น SET, NYSE, Binance',
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),

                          // 4. Default Holding Account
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

                          // 4.5 Custom Portfolio Grouping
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
                                      Icon(Icons.folder_rounded, size: 18, color: accent),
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

                          // 5. If Bond: extra fields
                          if (_selectedAssetType == 'bond') ...[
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
                                        style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 13.5),
                                      ),
                                    ),
                                    Icon(Icons.calendar_today, size: 18, color: accent),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],

                          // 6. Auto Price Sync Settings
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
                                  Text(
                                    l10n.priceSyncSectionTitle,
                                    style: TextStyle(
                                      fontFamily: VaultTheme.fontFamily,
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                      color: primaryText,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  AppDropdownFormField<PriceSyncMode>(
                                    isExpanded: true,
                                    dropdownColor: surface,
                                    style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 14),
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
                                      style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 14),
                                      decoration: AdaptiveFormModalShell.inputDecoration(
                                        context,
                                        labelText: l10n.priceSyncSymbolLabel,
                                        hintText: l10n.priceSyncSymbolHint,
                                      ),
                                    ),
                                  ],
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: 12),

                          // 7. Note
                          TextFormField(
                            controller: _noteController,
                            style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 14),
                            decoration: AdaptiveFormModalShell.inputDecoration(
                              context,
                              labelText: 'บันทึกช่วยจำ (Note)',
                              hintText: 'เช่น พอร์ตระยะยาวปันผล',
                            ),
                          ),
                          const SizedBox(height: 24),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
      bottomNavigationBar: SafeArea(
        child: Container(
          decoration: BoxDecoration(
            color: surface,
            border: Border(top: BorderSide(color: border.withValues(alpha: 0.65), width: 0.6)),
          ),
          child: Center(
            heightFactor: 1.0,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: SizedBox(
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
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
