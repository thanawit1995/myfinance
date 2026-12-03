import 'dart:convert';
import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/widgets/app_icon_selector.dart';
import '../../../../core/widgets/category_icon_helper.dart';
import '../../../../l10n/app_localizations.dart';
import '../domain/market_price_config.dart';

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
    _symbolController.dispose();
    _nameController.dispose();
    _marketController.dispose();
    _noteController.dispose();
    _couponRateController.dispose();
    _priceSyncSymbolController.dispose();
    super.dispose();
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

    if (widget.assetToEdit == null) {
      // Create
      await invDao.createAsset(
        AssetsCompanion.insert(
          id: const Uuid().v4(),
          symbol: _symbolController.text.trim().toUpperCase(),
          name: _nameController.text.trim(),
          assetType: _selectedAssetType,
          currencyCode: _selectedCurrency,
          defaultAccountId: _selectedAccountId!,
          icon: Value(_selectedIcon),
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
    return Scaffold(
      appBar: AppBar(
        title: Text(isEditing ? 'แก้ไขข้อมูลสินทรัพย์' : 'เพิ่มสินทรัพย์ใหม่'),
      ),
      body: _isLoadingInitialData
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Form(
                  key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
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
                          color: Theme.of(context).colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Theme.of(context).colorScheme.primary),
                        ),
                        child: Center(
                          child: _selectedIcon != null
                              ? CategoryIconHelper.buildIconWidget(
                                  _selectedIcon,
                                  size: 26,
                                  color: Theme.of(context).colorScheme.onPrimaryContainer,
                                )
                              : Icon(
                                  Icons.pie_chart,
                                  size: 26,
                                  color: Theme.of(context).colorScheme.onPrimaryContainer,
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'ไอคอนสินทรัพย์',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                          ),
                          Text(
                            'แตะที่กล่องเพื่อเลือกไอคอนที่ต้องการ',
                            style: TextStyle(fontSize: 11.5, color: Colors.grey),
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
                  decoration: const InputDecoration(
                    labelText: 'สัญลักษณ์ / ตัวย่อ (Symbol) *',
                    hintText: 'เช่น PTT, VOO, BTC, ทองแท่ง 96.5%',
                    border: OutlineInputBorder(),
                  ),
                  validator: (val) => val == null || val.trim().isEmpty ? 'กรุณาระบุสัญลักษณ์' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    labelText: 'ชื่อเต็มของสินทรัพย์ *',
                    hintText: 'เช่น บริษัท ปตท. จำกัด (มหาชน)',
                    border: OutlineInputBorder(),
                  ),
                  validator: (val) => val == null || val.trim().isEmpty ? 'กรุณาระบุชื่อสินทรัพย์' : null,
                ),
                const SizedBox(height: 12),

                // 2. Asset Type Dropdown
                DropdownButtonFormField<String>(
                  decoration: const InputDecoration(labelText: 'ประเภทสินทรัพย์', border: OutlineInputBorder()),
                  initialValue: _selectedAssetType,
                  items: _assetTypes.map((t) => DropdownMenuItem(value: t['key'], child: Text(t['label']!))).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() {
                        _selectedAssetType = val;
                        // Auto-suggest currency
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
                      flex: 1,
                      child: DropdownButtonFormField<String>(
                        decoration: const InputDecoration(labelText: 'สกุลเงิน', border: OutlineInputBorder()),
                        initialValue: _selectedCurrency,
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
                      flex: 2,
                      child: TextFormField(
                        controller: _marketController,
                        decoration: const InputDecoration(
                          labelText: 'ตลาด / Exchange',
                          hintText: 'เช่น SET, NYSE, Binance',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // 4. Default Holding Account
                DropdownButtonFormField<String>(
                  decoration: const InputDecoration(labelText: 'บัญชีที่ถือครอง *', border: OutlineInputBorder()),
                  initialValue: _selectedAccountId,
                  items: _accounts.map((a) {
                    return DropdownMenuItem(
                      value: a.id,
                      child: Text('${a.name} (${a.currencyCode}) [${a.isDomestic ? "ไทย" : "ต่างประเทศ"}]'),
                    );
                  }).toList(),
                  onChanged: (val) => setState(() => _selectedAccountId = val),
                ),
                const SizedBox(height: 12),

                // 4.5 Custom Portfolio Grouping
                DropdownButtonFormField<String?>(
                  decoration: const InputDecoration(
                    labelText: 'จัดเข้าพอร์ตลงทุน (Portfolio)',
                    hintText: 'ไม่ระบุพอร์ต (ค่าเริ่มต้น)',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.pie_chart_outline_rounded),
                  ),
                  initialValue: _selectedPortfolioId,
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('ไม่จัดเข้าพอร์ต (ทั่วไป)'),
                    ),
                    ..._portfolios.map((p) {
                      return DropdownMenuItem<String?>(
                        value: p.id,
                        child: Row(
                          children: [
                            Icon(Icons.folder_rounded, size: 18, color: Theme.of(context).colorScheme.primary),
                            const SizedBox(width: 8),
                            Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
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
                    decoration: const InputDecoration(
                      labelText: 'อัตราดอกเบี้ยหน้าตั๋ว (% ต่อปี)',
                      hintText: 'เช่น 3.5',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(_maturityDate == null
                        ? 'วันครบกำหนดไถ่ถอน (แตะเพื่อเลือก)'
                        : 'วันครบกำหนด: ${_maturityDate!.day}/${_maturityDate!.month}/${_maturityDate!.year}'),
                    trailing: const Icon(Icons.calendar_today),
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
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                        ),
                        const SizedBox(height: 8),
                        DropdownButtonFormField<PriceSyncMode>(
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText: l10n.priceSyncModeLabel,
                            border: const OutlineInputBorder(),
                          ),
                          initialValue: _priceSyncMode,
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
                            decoration: InputDecoration(
                              labelText: l10n.priceSyncSymbolLabel,
                              hintText: l10n.priceSyncSymbolHint,
                              border: const OutlineInputBorder(),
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
                  decoration: const InputDecoration(
                    labelText: 'บันทึกช่วยจำ (Note)',
                    hintText: 'เช่น พอร์ตระยะยาวปันผล',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            onPressed: _submit,
            child: Text(
              isEditing ? 'บันทึกการแก้ไข' : 'บันทึกสินทรัพย์',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
        ),
      ),
    );
  }
}
