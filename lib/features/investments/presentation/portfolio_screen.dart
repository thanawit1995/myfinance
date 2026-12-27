import 'package:decimal/decimal.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/database/daos/investments_dao.dart';
import '../../../../core/money/money.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/vault_theme.dart';
import 'asset_form_dialog.dart';
import 'buy_sell_trade_dialog.dart';
import 'dividend_income_dialog.dart';
import 'monthly_valuation_screen.dart';
import 'portfolio_export_sheet.dart';
import 'lot_inspection_screen.dart';
import 'price_sync_summary_sheet.dart';
import '../data/market_price_sync_controller.dart';
import '../domain/portfolio_icon_helper.dart';
import '../domain/portfolio_rebalance_export_service.dart';
import '../../settings/presentation/trash_bin_screen.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../core/widgets/adaptive_form_modal.dart';
import '../../../../core/widgets/app_icon_selector.dart';
import '../../../../core/widgets/category_icon_helper.dart';

class PortfolioScreen extends ConsumerStatefulWidget {
  final int initialTab;
  final String? initialDividendSearch;

  const PortfolioScreen({
    super.key,
    this.initialTab = 0,
    this.initialDividendSearch,
  });

  @override
  ConsumerState<PortfolioScreen> createState() => _PortfolioScreenState();
}

class _PortfolioScreenState extends ConsumerState<PortfolioScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  String _selectedCategoryFilter = 'all';
  String? _selectedPortfolioFilter; // null means 'all', or portfolio UUID
  String _selectedSortOption = 'value_desc'; // 'value_desc', 'value_asc', 'pnl_pct_desc', 'pnl_pct_asc', 'name_asc'
  bool _isPortfolioFilterMode = false; // toggle between Category chips and Portfolio chips
  bool _isSyncingPrices = false;
  int? _selectedRealizedYear;
  bool _groupTradesByAsset = false;
  String _tradeTypeFilter = 'all'; // 'all', 'buy', 'sell'
  bool _isTradeSearchExpanded = false;
  final TextEditingController _tradeSearchController = TextEditingController();
  int? _selectedDividendYear;
  bool _groupDividendsByAsset = false;
  bool _isDividendSearchExpanded = false;
  final TextEditingController _dividendSearchController = TextEditingController();
  Map<String, int> _dividendTotalsByAsset = {};
  late Future<List<dynamic>> _dataFuture;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 4,
      initialIndex: widget.initialTab.clamp(0, 3),
      vsync: this,
    );
    if (widget.initialDividendSearch != null && widget.initialDividendSearch!.trim().isNotEmpty) {
      _dividendSearchController.text = widget.initialDividendSearch!.trim();
      _isDividendSearchExpanded = true;
    }
    _reloadFuture();
  }

  void _reloadFuture() {
    final invDao = ref.read(investmentsDaoProvider);
    _dataFuture = Future.wait([
      invDao.getPortfolioSummary(),
      invDao.getAllPortfolios(),
      invDao.getRealizedGainLossByYear(),
      invDao.getInvestmentTrades(),
      invDao.getInvestmentIncomes(),
    ]);
  }

  void _refreshData() {
    if (mounted) {
      setState(() {
        _reloadFuture();
      });
    }
  }

  Future<void> _syncMarketPrices() async {
    if (_isSyncingPrices) return;
    setState(() => _isSyncingPrices = true);
    try {
      final controller = ref.read(marketPriceSyncControllerProvider);
      final report = await controller.syncAllAssets(
        persistToDb: false,
        forceRefresh: true,
      );
      if (!mounted) return;
      setState(() => _isSyncingPrices = false);

      final saved = await PriceSyncSummarySheet.show(
        context,
        report,
        onConfirmSave: () async {
          await controller.applySyncReport(report);
        },
      );

      if (saved == true && mounted) {
        ref.read(transactionsVersionProvider.notifier).state++;
        _refreshData();
        final l10n = AppLocalizations.of(context)!;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.priceSyncSavedSuccess(report.updatedCount))),
        );
      }
    } catch (e) {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context)!;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${l10n.priceSyncReasonFetchError}: $e')),
      );
    } finally {
      if (mounted && _isSyncingPrices) {
        setState(() => _isSyncingPrices = false);
      }
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _tradeSearchController.dispose();
    _dividendSearchController.dispose();
    super.dispose();
  }

  String _getCategoryName(String type, bool isThai) {
    switch (type) {
      case 'all':
        return isThai ? 'ทั้งหมด' : 'All';
      case 'foreign_stock':
        return isThai ? 'หุ้นต่างประเทศ' : 'Foreign Stocks';
      case 'thai_stock':
        return isThai ? 'หุ้นไทย' : 'Thai Stocks';
      case 'mutual_fund':
        return isThai ? 'กองทุนรวม' : 'Mutual Funds';
      case 'gold':
        return isThai ? 'ทองคำ' : 'Gold';
      case 'crypto':
        return isThai ? 'คริปโต' : 'Crypto';
      case 'bond':
        return isThai ? 'พันธบัตร/หุ้นกู้' : 'Bonds';
      case 'etf':
        return 'ETF';
      default:
        return type.toUpperCase();
    }
  }

  Widget _buildCompactAssetIcon(ThemeData theme, String? icon, String symbol) {
    if (icon != null && icon.startsWith('data:image')) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 34,
          height: 34,
          child: CategoryIconHelper.buildIconWidget(icon, size: 34),
        ),
      );
    }
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: theme.colorScheme.primary.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Center(
        child: icon != null
            ? CategoryIconHelper.buildIconWidget(
                icon,
                size: 18,
                color: theme.colorScheme.primary,
              )
            : Text(
                symbol.isNotEmpty ? symbol.substring(0, 1) : '?',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: theme.colorScheme.primary,
                ),
              ),
      ),
    );
  }

  String _getSortName(String option, bool isThai) {
    switch (option) {
      case 'value_desc':
        return isThai ? 'มูลค่ามาก → น้อย' : 'Value High → Low';
      case 'value_asc':
        return isThai ? 'มูลค่าน้อย → มาก' : 'Value Low → High';
      case 'pnl_pct_desc':
        return isThai ? 'กำไร % มากสุด' : 'Gain % High → Low';
      case 'pnl_pct_asc':
        return isThai ? 'กำไร % น้อยสุด' : 'Gain % Low → High';
      case 'name_asc':
        return isThai ? 'ชื่อสินทรัพย์ A → Z' : 'Name A → Z';
      default:
        return option;
    }
  }

  String _formatUnitPrice(Decimal price, String currencyCode) {
    final prefix = currencyCode == 'USD'
        ? '\$'
        : (currencyCode == 'THB' ? '฿' : '$currencyCode ');
    final d = price.toDouble();
    if (d < 1000) {
      final fixed4 = price.round(scale: 4).toStringAsFixed(4);
      if (!fixed4.endsWith('00')) {
        // Keep up to 4 significant decimals (e.g., Thai fund NAV 14.3125), strip extra trailing 0
        final trimmed = fixed4.replaceFirst(RegExp(r'0+$'), '');
        final parts = trimmed.split('.');
        final frac = parts.length > 1 ? parts[1].padRight(2, '0') : '00';
        final intPart = NumberFormat('#,##0', 'en_US').format(int.parse(parts[0]));
        return '$prefix$intPart.$frac';
      }
    }
    return '$prefix${NumberFormat('#,##0.00', 'en_US').format(d)}';
  }

  Widget _buildHoldingDetailChip(
    BuildContext context, {
    required String label,
    required String value,
    String? subValue,
  }) {
    final theme = Theme.of(context);
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: theme.colorScheme.onSurface,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          if (subValue != null)
            Text(
              subValue,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10,
                color: theme.colorScheme.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
        ],
      ),
    );
  }

  void _showHoldingOptions(BuildContext context, PortfolioAssetHolding holding) {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final l10n = AppLocalizations.of(context);
    final currentUnit = holding.currentPriceOriginal ??
        (Decimal.fromInt(holding.currentPriceOriginalSatang) * Decimal.parse('0.01'));
    final costMoney = Money(holding.totalCostThbSatang);
    final unitThbSub = holding.asset.currencyCode != 'THB'
        ? '≈ ${Money(holding.currentPriceThbSatang).format(symbol: '฿')}'
        : null;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (sheetContext) {
        final sheetTheme = Theme.of(sheetContext);
        final maxSheetHeight = MediaQuery.sizeOf(sheetContext).height * 0.85;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxSheetHeight),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    leading: Builder(
                      builder: (context) {
                        final icon = holding.asset.icon;
                        if (icon != null && icon.startsWith('data:image')) {
                          return SizedBox(
                            width: 40,
                            height: 40,
                            child: CategoryIconHelper.buildIconWidget(icon, size: 40),
                          );
                        }
                        return CircleAvatar(
                          backgroundColor: sheetTheme.colorScheme.primaryContainer,
                          child: icon != null
                              ? CategoryIconHelper.buildIconWidget(icon, size: 22, color: sheetTheme.colorScheme.primary)
                              : Text(holding.asset.symbol.isNotEmpty ? holding.asset.symbol.substring(0, 1) : '?'),
                        );
                      },
                    ),
                    title: Text('${holding.asset.symbol} - ${holding.asset.name}', style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text(holding.asset.currencyCode),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: sheetTheme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildHoldingDetailChip(
                            sheetContext,
                            label: isThai ? 'หน่วยถือครอง' : 'Units Held',
                            value: '${holding.totalQuantity}',
                          ),
                          const SizedBox(width: 10),
                          _buildHoldingDetailChip(
                            sheetContext,
                            label: isThai ? 'ต้นทุนรวม' : 'Total Cost',
                            value: costMoney.format(symbol: '฿'),
                          ),
                          const SizedBox(width: 10),
                          _buildHoldingDetailChip(
                            sheetContext,
                            label: isThai ? 'ราคา/หน่วย' : 'Unit Price',
                            value: _formatUnitPrice(currentUnit, holding.asset.currencyCode),
                            subValue: unitThbSub,
                          ),
                        ],
                      ),
                    ),
                  ),
                  if ((_dividendTotalsByAsset[holding.asset.id] ?? 0) > 0)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: AppTheme.incomeColor(sheetContext).withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: AppTheme.incomeColor(sheetContext).withValues(alpha: 0.28),
                            width: 0.75,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.savings_outlined,
                              size: 16,
                              color: AppTheme.incomeColor(sheetContext),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                l10n?.invDividendTotalReceived ?? (isThai ? 'ปันผลสะสม' : 'Total Dividends'),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: sheetTheme.colorScheme.onSurface,
                                ),
                              ),
                            ),
                            Text(
                              '+${Money(_dividendTotalsByAsset[holding.asset.id]!).format(symbol: '฿')}',
                              style: VaultTheme.tabular(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.incomeColor(sheetContext),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const Divider(height: 1),
                  ListTile(
                    visualDensity: VisualDensity.compact,
                    leading: const Icon(Icons.add_shopping_cart, color: Colors.blue),
                    title: Text(isThai ? 'ซื้อเพิ่ม (Buy)' : 'Buy more (Buy)'),
                    onTap: () async {
                      Navigator.pop(sheetContext);
                      final ok = await BuySellTradeDialog.show(context, initialAsset: holding.asset, initialIsBuy: true);
                      if (ok == true && mounted) _refreshData();
                    },
                  ),
                  ListTile(
                    visualDensity: VisualDensity.compact,
                    leading: const Icon(Icons.sell, color: Colors.green),
                    title: Text(isThai ? 'ขายทำกำไร/ตัดขาดทุน (Sell FIFO)' : 'Sell (Sell FIFO)'),
                    onTap: () async {
                      Navigator.pop(sheetContext);
                      final ok = await BuySellTradeDialog.show(context, initialAsset: holding.asset, initialIsBuy: false);
                      if (ok == true && mounted) _refreshData();
                    },
                  ),
                  ListTile(
                    visualDensity: VisualDensity.compact,
                    leading: const Icon(Icons.payments_outlined, color: Colors.teal),
                    title: Text(
                      l10n?.recordDividendInterest ??
                          (isThai ? 'บันทึกเงินปันผล / ดอกเบี้ย' : 'Record Dividend / Interest'),
                    ),
                    onTap: () async {
                      Navigator.pop(sheetContext);
                      final ok = await DividendIncomeDialog.show(context, initialAsset: holding.asset);
                      if (ok == true && mounted) {
                        ref.read(transactionsVersionProvider.notifier).state++;
                        _refreshData();
                      }
                    },
                  ),
                  ListTile(
                    visualDensity: VisualDensity.compact,
                    leading: Icon(Icons.savings_outlined, color: AppTheme.incomeColor(sheetContext)),
                    title: Text(
                      l10n?.invDividendViewForAsset ??
                          (isThai ? 'ดูประวัติปันผลของสินทรัพย์นี้' : 'View Dividend History'),
                    ),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      setState(() {
                        _selectedDividendYear = null;
                        _dividendSearchController.text = holding.asset.symbol;
                        _isDividendSearchExpanded = true;
                      });
                      _tabController.animateTo(3);
                    },
                  ),
                  ListTile(
                    visualDensity: VisualDensity.compact,
                    leading: const Icon(Icons.receipt_long, color: Colors.purple),
                    title: Text(isThai ? 'ตรวจสอบ Lot และประวัติการตัดขาย (FIFO)' : 'Inspect Lots & FIFO history'),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      LotInspectionScreen.show(context, holding.asset);
                    },
                  ),
                  ListTile(
                    visualDensity: VisualDensity.compact,
                    leading: Icon(Icons.folder_special_rounded, color: sheetTheme.colorScheme.primary),
                    title: Text(l10n?.portfolioAssignToPortfolio ?? (isThai ? 'จัดเข้าพอร์ตการลงทุน' : 'Assign to Portfolio')),
                    onTap: () async {
                      Navigator.pop(sheetContext);
                      await _showAssignPortfolioSheet(context, holding.asset);
                    },
                  ),
                  ListTile(
                    visualDensity: VisualDensity.compact,
                    leading: const Icon(Icons.edit, color: Colors.orange),
                    title: Text(l10n?.portfolioEditAssetInfo ?? (isThai ? 'แก้ไขข้อมูลสินทรัพย์' : 'Edit Asset Info')),
                    onTap: () async {
                      Navigator.pop(sheetContext);
                      final ok = await AssetFormDialog.show(context, assetToEdit: holding.asset);
                      if (ok == true && mounted) _refreshData();
                    },
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _showAssignPortfolioSheet(BuildContext context, Asset asset) async {
    final invDao = ref.read(investmentsDaoProvider);
    final l10n = AppLocalizations.of(context);
    final isThai = Localizations.localeOf(context).languageCode == 'th';

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (modalCtx, setModalState) {
            final theme = Theme.of(modalCtx);
            final maxHeight = MediaQuery.sizeOf(modalCtx).height * 0.75;
            return SafeArea(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxHeight),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
                  child: FutureBuilder<List<InvestmentPortfolio>>(
                    future: invDao.getAllPortfolios(),
                    builder: (ctx, snapshot) {
                      final portfolios = snapshot.data ?? [];
                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      l10n?.portfolioSelectPortfolioTitle ??
                                          (isThai ? 'เลือกพอร์ตการลงทุน' : 'Select Portfolio'),
                                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${asset.symbol} · ${asset.name}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.close),
                                onPressed: () => Navigator.pop(modalCtx),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          const Divider(height: 1),
                          const SizedBox(height: 6),
                          ListTile(
                            visualDensity: VisualDensity.compact,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            leading: Icon(
                              Icons.layers_clear_outlined,
                              color: asset.portfolioId == null
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                            title: Text(
                              l10n?.portfolioUnassignedOption ??
                                  (isThai ? 'ทั่วไป (ไม่มีพอร์ต)' : 'General (No Portfolio)'),
                              style: TextStyle(
                                fontWeight: asset.portfolioId == null ? FontWeight.w700 : FontWeight.normal,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                            trailing: asset.portfolioId == null
                                ? Icon(Icons.check_circle, color: theme.colorScheme.primary)
                                : null,
                            onTap: () async {
                              await invDao.setAssetPortfolio(asset.id, null);
                              if (!modalCtx.mounted) return;
                              Navigator.pop(modalCtx);
                              if (!mounted) return;
                              _refreshData();
                              ScaffoldMessenger.of(this.context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    l10n?.portfolioAssignedSuccess(asset.symbol) ??
                                        (isThai ? 'อัปเดตพอร์ตของ ${asset.symbol} เรียบร้อยแล้ว' : 'Updated portfolio for ${asset.symbol}'),
                                  ),
                                ),
                              );
                            },
                          ),
                          ...portfolios.map((p) {
                            final isSelected = asset.portfolioId == p.id;
                            return ListTile(
                              visualDensity: VisualDensity.compact,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              leading: PortfolioIconHelper.buildPortfolioIcon(
                                p.color,
                                size: 24,
                                fallbackColor: isSelected
                                    ? theme.colorScheme.primary
                                    : theme.colorScheme.onSurfaceVariant,
                              ),
                              title: Text(
                                p.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.normal,
                                  color: theme.colorScheme.onSurface,
                                ),
                              ),
                              subtitle: p.description != null && p.description!.isNotEmpty
                                  ? Text(
                                      p.description!,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: 12, color: theme.colorScheme.onSurfaceVariant),
                                    )
                                  : null,
                              trailing: isSelected
                                  ? Icon(Icons.check_circle, color: theme.colorScheme.primary)
                                  : null,
                              onTap: () async {
                                await invDao.setAssetPortfolio(asset.id, p.id);
                                if (!modalCtx.mounted) return;
                                Navigator.pop(modalCtx);
                                if (!mounted) return;
                                _refreshData();
                                ScaffoldMessenger.of(this.context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      l10n?.portfolioAssignedSuccess(asset.symbol) ??
                                          (isThai ? 'อัปเดตพอร์ตของ ${asset.symbol} เรียบร้อยแล้ว' : 'Updated portfolio for ${asset.symbol}'),
                                    ),
                                  ),
                                );
                              },
                            );
                          }),
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.tonalIcon(
                              icon: const Icon(Icons.add),
                              label: Text(
                                l10n?.portfolioCreateNew ?? (isThai ? 'สร้างพอร์ตลงทุนใหม่' : 'Create New Portfolio'),
                              ),
                              onPressed: () async {
                                await _showCreateOrEditPortfolioDialog(context, invDao, isThai);
                                setModalState(() {});
                                if (mounted) _refreshData();
                              },
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _confirmDeleteAsset(Asset asset) async {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isThai ? 'ลบสินทรัพย์ ${asset.symbol}' : 'Delete Asset ${asset.symbol}'),
        content: Text(isThai
            ? 'คุณต้องการลบสินทรัพย์ "${asset.name}" ออกจากระบบใช่หรือไม่?'
            : 'Are you sure you want to delete "${asset.name}" from the system?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(isThai ? 'ยกเลิก' : 'Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(isThai ? 'ลบสินทรัพย์' : 'Delete Asset'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await ref.read(investmentsDaoProvider).softDeleteAsset(asset.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isThai ? 'ลบสินทรัพย์ ${asset.symbol} ย้ายไปถังขยะเรียบร้อยแล้ว' : '${asset.symbol} moved to trash bin'),
            action: SnackBarAction(
              label: isThai ? 'กู้คืน' : 'Undo',
              onPressed: () async {
                await ref.read(investmentsDaoProvider).restoreAsset(asset.id);
                if (mounted) {
                  _refreshData();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(isThai ? 'กู้คืน ${asset.symbol} สำเร็จ' : 'Restored ${asset.symbol}')),
                  );
                }
              },
            ),
            duration: const Duration(seconds: 4),
          ),
        );
        _refreshData();
      }
    }
  }

  Future<void> _confirmDeleteTrade(InvestmentTradeRecord trade) async {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final isBuy = trade.tradeType == 'buy';
    final symbol = trade.asset?.symbol ?? (isThai ? 'สินทรัพย์' : 'Asset');
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isThai
            ? 'ยืนยันลบรายการ${isBuy ? "ซื้อ" : "ขาย"} $symbol'
            : 'Confirm Delete ${isBuy ? "Buy" : "Sell"} $symbol'),
        content: Text(
          isThai
              ? (isBuy
                  ? 'คุณต้องการลบรายการซื้อ $symbol ใช่หรือไม่?\n\nระบบจะยกเลิก Lot นี้ และคำนวณต้นทุน/กำไร FIFO ใหม่ทั้งหมดให้อัตโนมัติ'
                  : 'คุณต้องการลบรายการขาย $symbol ใช่หรือไม่?\n\nระบบจะคืนหุ้นกลับเข้าพอร์ต และคำนวณต้นทุน/กำไร FIFO ใหม่ทั้งหมดให้อัตโนมัติ')
              : (isBuy
                  ? 'Delete buy record for $symbol?\n\nThis lot will be cancelled and FIFO cost/gain recalculated automatically.'
                  : 'Delete sell record for $symbol?\n\nShares will be returned to portfolio and FIFO cost/gain recalculated automatically.'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(isThai ? 'ยกเลิก' : 'Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(isThai ? 'ลบรายการ' : 'Delete Record'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await ref.read(transactionsDaoProvider).softDeleteTransaction(trade.id);
      if (mounted) {
        _refreshData();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isThai
                ? 'ลบรายการ${isBuy ? "ซื้อ" : "ขาย"} $symbol เรียบร้อยแล้ว'
                : 'Deleted ${isBuy ? "buy" : "sell"} $symbol'),
          ),
        );
      }
    }
  }

  Future<void> _showManagePortfoliosDialog(BuildContext context, InvestmentsDao invDao, bool isThai) async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (modalCtx, setModalState) {
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.only(
                  left: 20,
                  right: 20,
                  top: 20,
                  bottom: MediaQuery.of(modalCtx).viewInsets.bottom + 16,
                ),
                child: FutureBuilder<List<InvestmentPortfolio>>(
                  future: invDao.getAllPortfolios(),
                  builder: (ctx, snapshot) {
                    final portfolios = snapshot.data ?? [];
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              isThai ? 'จัดการพอร์ตการลงทุน (Portfolios)' : 'Manage Portfolios',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                            ),
                            IconButton(
                              icon: const Icon(Icons.close),
                              onPressed: () => Navigator.pop(modalCtx),
                            ),
                          ],
                        ),
                        Text(
                          isThai
                              ? 'แบ่งพอร์ตตามเป้าหมาย เช่น พอร์ตเกษียณ (DCA), พอร์ตปันผล, พอร์ตเก็งกำไร'
                              : 'Group assets by objective (e.g. Retirement DCA, Dividend, Speculation)',
                          style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.onSurfaceVariant),
                        ),
                        const SizedBox(height: 14),
                        const Divider(height: 1),
                        const SizedBox(height: 8),

                        if (portfolios.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 20),
                            child: Center(
                              child: Text(
                                isThai ? 'ยังไม่มีพอร์ตที่สร้างเอง' : 'No custom portfolios yet',
                                style: const TextStyle(color: Colors.grey),
                              ),
                            ),
                          )
                        else
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxHeight: 280),
                            child: ListView.separated(
                              shrinkWrap: true,
                              itemCount: portfolios.length,
                              separatorBuilder: (_, _) => const Divider(height: 1),
                              itemBuilder: (ctx, i) {
                                final p = portfolios[i];
                                return ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: CircleAvatar(
                                    backgroundColor: Colors.indigo.shade50,
                                    child: PortfolioIconHelper.buildPortfolioIcon(
                                      p.color,
                                      size: 24,
                                      fallbackColor: Colors.indigo,
                                    ),
                                  ),
                                  title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                                  subtitle: p.description != null && p.description!.isNotEmpty
                                      ? Text(p.description!, maxLines: 1, overflow: TextOverflow.ellipsis)
                                      : null,
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        icon: const Icon(Icons.edit_outlined, size: 20),
                                        onPressed: () async {
                                          await _showCreateOrEditPortfolioDialog(context, invDao, isThai, portfolioToEdit: p);
                                          setModalState(() {});
                                        },
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.delete_outline, size: 20, color: Colors.red),
                                        onPressed: () async {
                                          final confirm = await showDialog<bool>(
                                            context: context,
                                            builder: (c) => AlertDialog(
                                              title: Text(isThai ? 'ลบพอร์ต ${p.name}' : 'Delete Portfolio ${p.name}'),
                                              content: Text(
                                                isThai
                                                    ? 'สินทรัพย์ที่อยู่ในพอร์ตนี้จะไม่ถูกลบ แต่จะเปลี่ยนเป็นสถานะ "ทั่วไป (ไม่มีพอร์ต)"'
                                                    : 'Assets in this portfolio will not be deleted; they will be set to unassigned.',
                                              ),
                                              actions: [
                                                TextButton(onPressed: () => Navigator.pop(c, false), child: Text(isThai ? 'ยกเลิก' : 'Cancel')),
                                                FilledButton(
                                                  style: FilledButton.styleFrom(backgroundColor: Colors.red),
                                                  onPressed: () => Navigator.pop(c, true),
                                                  child: Text(isThai ? 'ลบพอร์ต' : 'Delete'),
                                                ),
                                              ],
                                            ),
                                          );
                                          if (confirm == true) {
                                            await invDao.deletePortfolio(p.id);
                                            if (_selectedPortfolioFilter == p.id) {
                                              _selectedPortfolioFilter = null;
                                            }
                                            setModalState(() {});
                                            if (mounted) setState(() {});
                                          }
                                        },
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),

                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            icon: const Icon(Icons.add),
                            label: Text(isThai ? 'สร้างพอร์ตลงทุนใหม่' : 'Create New Portfolio'),
                            onPressed: () async {
                              await _showCreateOrEditPortfolioDialog(context, invDao, isThai);
                              setModalState(() {});
                            },
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _showCreateOrEditPortfolioDialog(
    BuildContext context,
    InvestmentsDao invDao,
    bool isThai, {
    InvestmentPortfolio? portfolioToEdit,
  }) async {
    final nameCtrl = TextEditingController(text: portfolioToEdit?.name ?? '');
    final descCtrl = TextEditingController(text: portfolioToEdit?.description ?? '');
    String? selectedIconKey = PortfolioIconHelper.extractIconKey(portfolioToEdit?.color);
    final isEdit = portfolioToEdit != null;

    bool? result;
    try {
      result = await showAdaptiveFormModal<bool>(
      context: context,
      builder: (dlgCtx, isBottomSheet) {
        final primaryText = VaultTheme.primaryText(dlgCtx);
        final accent = VaultTheme.accent(dlgCtx);
        final isDark = VaultTheme.isDark(dlgCtx);
        return StatefulBuilder(
          builder: (dlgCtx, setModalState) => AdaptiveFormModalShell(
            isBottomSheet: isBottomSheet,
            title: isEdit
                ? (isThai ? 'แก้ไขพอร์ต' : 'Edit Portfolio')
                : (isThai ? 'สร้างพอร์ตลงทุนใหม่' : 'Create New Portfolio'),
            leadingIcon: Icons.folder_special_outlined,
            maxDialogWidth: 460,
            body: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: InkWell(
                    onTap: () async {
                      final chosen = await AppIconSelector.show(
                        dlgCtx,
                        currentIcon: selectedIconKey,
                      );
                      if (chosen != null) {
                        setModalState(() => selectedIconKey = chosen);
                      }
                    },
                    borderRadius: BorderRadius.circular(14),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: isDark ? 0.20 : 0.10),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: accent.withValues(alpha: 0.5)),
                          ),
                          child: Center(
                            child: selectedIconKey != null
                                ? CategoryIconHelper.buildIconWidget(
                                    selectedIconKey,
                                    size: 34,
                                    color: accent,
                                  )
                                : Icon(
                                    Icons.folder_special_rounded,
                                    size: 28,
                                    color: accent,
                                  ),
                          ),
                        ),
                        Positioned(
                          right: -4,
                          bottom: -4,
                          child: Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              color: accent,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: VaultTheme.surface(dlgCtx),
                                width: 1.5,
                              ),
                            ),
                            child: Icon(
                              Icons.edit_rounded,
                              size: 12,
                              color: isDark ? const Color(0xFF161311) : Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: nameCtrl,
                  autofocus: true,
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 14,
                    color: primaryText,
                  ),
                  decoration: AdaptiveFormModalShell.inputDecoration(
                    dlgCtx,
                    labelText: isThai
                        ? 'ชื่อพอร์ต (เช่น DCA เกษียณ, หุ้นปันผล)'
                        : 'Portfolio Name',
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: descCtrl,
                  maxLines: 2,
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 13.5,
                    color: primaryText,
                  ),
                  decoration: AdaptiveFormModalShell.inputDecoration(
                    dlgCtx,
                    labelText: isThai ? 'คำอธิบาย (ไม่บังคับ)' : 'Description (Optional)',
                  ),
                ),
              ],
            ),
            footer: AdaptiveFormFooter(
              cancelLabel: isThai ? 'ยกเลิก' : 'Cancel',
              submitLabel: isThai ? 'บันทึก' : 'Save',
              onCancel: () => Navigator.pop(dlgCtx, false),
              onSubmit: () {
                if (nameCtrl.text.trim().isNotEmpty) {
                  Navigator.pop(dlgCtx, true);
                }
              },
            ),
          ),
        );
      },
      );

      if (result == true) {
        final encodedColor = PortfolioIconHelper.encodeIconKey(selectedIconKey) ??
            (PortfolioIconHelper.extractIconKey(portfolioToEdit?.color) == null
                ? portfolioToEdit?.color
                : null);
        if (isEdit) {
          await invDao.updatePortfolio(
            id: portfolioToEdit.id,
            name: nameCtrl.text.trim(),
            description: descCtrl.text.trim().isEmpty ? null : descCtrl.text.trim(),
            color: encodedColor,
          );
        } else {
          await invDao.createPortfolio(
            name: nameCtrl.text.trim(),
            description: descCtrl.text.trim().isEmpty ? null : descCtrl.text.trim(),
            color: encodedColor,
          );
        }
        if (mounted) setState(() {});
      }
    } finally {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        nameCtrl.dispose();
        descCtrl.dispose();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(transactionsVersionProvider, (prev, next) {
      if (prev != next && mounted) {
        setState(() {
          _reloadFuture();
        });
      }
    });

    final invDao = ref.watch(investmentsDaoProvider);
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final isThai = Localizations.localeOf(context).languageCode == 'th';

    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text((l10n?.portfolio ?? (isThai ? 'พอร์ตการลงทุน' : 'PORTFOLIO')).toUpperCase()),
        actions: [
          IconButton(
            tooltip: l10n?.syncMarketPrices ?? (isThai ? 'ซิงก์ราคาล่าสุด' : 'Sync Market Prices'),
            onPressed: _isSyncingPrices ? null : _syncMarketPrices,
            icon: _isSyncingPrices
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync_rounded),
          ),
          PopupMenuButton<String>(
            tooltip: isThai ? 'เมนูเพิ่มเติม' : 'More Options',
            popUpAnimationStyle: const AnimationStyle(
              curve: Curves.easeOutCubic,
              reverseCurve: Curves.easeInCubic,
              duration: Duration(milliseconds: 200),
              reverseDuration: Duration(milliseconds: 150),
            ),
            onSelected: (val) async {
              if (val == 'sync_prices') {
                await _syncMarketPrices();
              } else if (val == 'manage_portfolios') {
                await _showManagePortfoliosDialog(context, invDao, isThai);
                if (mounted) _refreshData();
              } else if (val == 'new_asset') {
                final ok = await AssetFormDialog.show(context, initialPortfolioId: _selectedPortfolioFilter);
                if (ok == true && mounted) _refreshData();
              } else if (val == 'income') {
                final ok = await DividendIncomeDialog.show(context);
                if (ok == true && mounted) _refreshData();
              } else if (val == 'valuation') {
                final ok = await MonthlyValuationScreen.show(context);
                if (ok == true && mounted) _refreshData();
              } else if (val == 'export_rebalance') {
                String? filterId;
                String? filterName;
                if (_isPortfolioFilterMode && _selectedPortfolioFilter != null) {
                  filterId = _selectedPortfolioFilter;
                  if (filterId == PortfolioRebalanceExportService.unassignedPortfolioKey) {
                    filterName = isThai ? 'ทั่วไป (ไม่มีพอร์ต)' : 'Unassigned';
                  } else {
                    final portfolios = await invDao.getAllPortfolios();
                    filterName = portfolios
                        .where((p) => p.id == filterId)
                        .firstOrNull
                        ?.name;
                  }
                }
                if (!context.mounted) return;
                await PortfolioExportSheet.show(
                  context,
                  activePortfolioFilterId: filterId,
                  activePortfolioFilterName: filterName,
                );
              } else if (val == 'trash') {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const TrashBinScreen(initialTab: 1),
                  ),
                );
                if (mounted) _refreshData();
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(value: 'sync_prices', child: Row(children: [Icon(Icons.sync_rounded, color: Theme.of(context).colorScheme.primary), const SizedBox(width: 8), Text(l10n?.syncMarketPrices ?? (isThai ? 'ซิงก์ราคาล่าสุด' : 'Sync Market Prices'))])),
              PopupMenuItem(value: 'manage_portfolios', child: Row(children: [const Icon(Icons.folder_special_rounded, color: Colors.indigo), const SizedBox(width: 8), Text(isThai ? 'จัดการพอร์ตการลงทุน (Portfolios)' : 'Manage Portfolios')])),
              PopupMenuItem(value: 'new_asset', child: Row(children: [const Icon(Icons.add), const SizedBox(width: 8), Text(isThai ? 'เพิ่มสินทรัพย์ใหม่' : 'Add New Asset')])),
              PopupMenuItem(value: 'income', child: Row(children: [const Icon(Icons.attach_money), const SizedBox(width: 8), Text(isThai ? 'บันทึกเงินปันผล/ดอกเบี้ย' : 'Record Dividend / Interest')])),
              PopupMenuItem(value: 'valuation', child: Row(children: [const Icon(Icons.price_change_outlined), const SizedBox(width: 8), Text(isThai ? 'อัปเดตราคาตลาดสิ้นเดือน' : 'Update Monthly Valuation')])),
              PopupMenuItem(value: 'export_rebalance', child: Row(children: [Icon(Icons.file_download_outlined, color: Theme.of(context).colorScheme.primary), const SizedBox(width: 8), Flexible(child: Text(l10n?.invExportMenuTitle ?? (isThai ? 'ส่งออกพอร์ตเพื่อจัดพอร์ต / Rebalance' : 'Export Portfolio & Rebalance'), overflow: TextOverflow.ellipsis))])),
              PopupMenuItem(value: 'trash', child: Row(children: [const Icon(Icons.delete_outline), const SizedBox(width: 8), Text(isThai ? 'ถังขยะหุ้น (กู้คืนหุ้นที่ลบ)' : 'Trash Bin (Restore Assets)')])),
            ],
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(44),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TabBar(
                controller: _tabController,
                isScrollable: true,
                tabAlignment: TabAlignment.center,
                indicatorSize: TabBarIndicatorSize.tab,
                dividerHeight: 0,
                labelPadding: const EdgeInsets.symmetric(horizontal: 14),
                labelStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
                unselectedLabelStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
                tabs: [
                  Tab(height: 42, text: l10n?.holdings ?? (isThai ? 'สินทรัพย์ที่ถือครอง' : 'Holdings')),
                  Tab(height: 42, text: l10n?.realizedPnl ?? (isThai ? 'กำไรที่รับรู้แล้ว' : 'Realized P&L')),
                  Tab(height: 42, text: l10n?.history ?? (isThai ? 'ประวัติการซื้อ-ขาย' : 'Trade History')),
                  Tab(height: 42, text: l10n?.invTabDividends ?? (isThai ? 'ปันผล/ดอกเบี้ย' : 'Dividends')),
                ],
              ),
              Divider(
                height: 1,
                thickness: 0.7,
                color: theme.colorScheme.outlineVariant.withValues(alpha: 0.55),
              ),
            ],
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: FutureBuilder<List<dynamic>>(
          future: _dataFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }

            final summary = snapshot.data?[0] as PortfolioSummary?;
            final portfolios = (snapshot.data?[1] as List<InvestmentPortfolio>?) ?? [];
            final realizedYears = (snapshot.data?[2] as List<RealizedGainLossYearSummary>?) ?? [];
            final tradeHistory = (snapshot.data?[3] as List<InvestmentTradeRecord>?) ?? [];
            final dividendIncomes = (snapshot.data != null && snapshot.data!.length > 4
                    ? (snapshot.data![4] as List<InvestmentIncomeRecord>?)
                    : null) ??
                [];
            final divTotals = <String, int>{};
            for (final inc in dividendIncomes) {
              divTotals[inc.assetId] = (divTotals[inc.assetId] ?? 0) + inc.netAmountThbSatang;
            }
            _dividendTotalsByAsset = divTotals;
            final holdings = summary?.holdings ?? [];

            return TabBarView(
              controller: _tabController,
              children: [
                // Tab 1: Holdings & Portfolio Overview
                _buildHoldingsTab(context, summary, holdings, portfolios, isThai),

                // Tab 2: Realized Gain/Loss Summary
                _buildRealizedGainLossTab(context, realizedYears, isThai),

                // Tab 3: Trade History
                _buildTradeHistoryTab(context, tradeHistory, isThai),

                // Tab 4: Dividends & Interest Tracking
                _buildDividendsTab(context, dividendIncomes, isThai),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildHoldingsTab(
    BuildContext context,
    PortfolioSummary? summary,
    List<PortfolioAssetHolding> holdings,
    List<InvestmentPortfolio> portfolios,
    bool isThai,
  ) {
    final theme = Theme.of(context);

    if (summary == null || (holdings.isEmpty && summary.uninvestedAssets.isEmpty)) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.show_chart, size: 64, color: Colors.grey.shade400),
            const SizedBox(height: 12),
            Text(isThai ? 'ยังไม่มีสินทรัพย์ในพอร์ตการลงทุน' : 'No assets in portfolio yet', style: const TextStyle(fontSize: 16, color: Colors.grey)),
            const SizedBox(height: 16),
            FilledButton.icon(
              icon: const Icon(Icons.add),
              label: Text(isThai ? 'เพิ่มสินทรัพย์และบันทึกซื้อ' : 'Add Asset & Record Buy'),
              onPressed: () async {
                final ok = await AssetFormDialog.show(context, initialPortfolioId: _selectedPortfolioFilter);
                if (ok == true && mounted) _refreshData();
              },
            ),
          ],
        ),
      );
    }

    // 1. Gather all unique categories present in holdings
    final availableCategories = <String>{'all'};
    for (final h in holdings) {
      availableCategories.add(h.asset.assetType);
    }

    // 2. Filter holdings by Category or Portfolio based on active mode
    final filteredHoldings = holdings.where((h) {
      if (_isPortfolioFilterMode) {
        if (_selectedPortfolioFilter != null) {
          if (_selectedPortfolioFilter == '__unassigned__') {
            return h.asset.portfolioId == null;
          } else {
            return h.asset.portfolioId == _selectedPortfolioFilter;
          }
        }
        return true;
      } else {
        if (_selectedCategoryFilter != 'all' && h.asset.assetType != _selectedCategoryFilter) {
          return false;
        }
        return true;
      }
    }).toList();

    // 2.1 Filter uninvested assets by Category or Portfolio based on active mode
    final filteredUninvestedAssets = summary.uninvestedAssets.where((a) {
      if (_isPortfolioFilterMode) {
        if (_selectedPortfolioFilter != null) {
          if (_selectedPortfolioFilter == '__unassigned__') {
            return a.portfolioId == null;
          } else {
            return a.portfolioId == _selectedPortfolioFilter;
          }
        }
        return true;
      } else {
        if (_selectedCategoryFilter != 'all' && a.assetType != _selectedCategoryFilter) {
          return false;
        }
        return true;
      }
    }).toList();

    // 3. Sort holdings (Default: value descending)
    filteredHoldings.sort((a, b) {
      switch (_selectedSortOption) {
        case 'value_asc':
          return a.currentValueThbSatang.compareTo(b.currentValueThbSatang);
        case 'pnl_pct_desc':
          final aPct = a.totalCostThbSatang > 0 ? (a.totalUnrealizedGainLossThbSatang / a.totalCostThbSatang) : 0.0;
          final bPct = b.totalCostThbSatang > 0 ? (b.totalUnrealizedGainLossThbSatang / b.totalCostThbSatang) : 0.0;
          return bPct.compareTo(aPct);
        case 'pnl_pct_asc':
          final aPct = a.totalCostThbSatang > 0 ? (a.totalUnrealizedGainLossThbSatang / a.totalCostThbSatang) : 0.0;
          final bPct = b.totalCostThbSatang > 0 ? (b.totalUnrealizedGainLossThbSatang / b.totalCostThbSatang) : 0.0;
          return aPct.compareTo(bPct);
        case 'name_asc':
          return a.asset.symbol.toLowerCase().compareTo(b.asset.symbol.toLowerCase());
        case 'value_desc':
        default:
          return b.currentValueThbSatang.compareTo(a.currentValueThbSatang);
      }
    });

    // 4. Calculate dynamic summary based on filter
    final displayValSatang = filteredHoldings.fold<int>(0, (sum, h) => sum + h.currentValueThbSatang);
    final displayCostSatang = filteredHoldings.fold<int>(0, (sum, h) => sum + h.totalCostThbSatang);
    final displayPnlSatang = displayValSatang - displayCostSatang;
    final isTotalProfit = displayPnlSatang >= 0;
    final pnlPct = displayCostSatang > 0 ? (displayPnlSatang / displayCostSatang) * 100.0 : 0.0;

    final displayPricePnlSatang = filteredHoldings.fold<int>(0, (sum, h) => sum + h.unrealizedPriceGainLossThbSatang);
    final displayFxPnlSatang = filteredHoldings.fold<int>(0, (sum, h) => sum + h.unrealizedFxGainLossThbSatang);

    final totalValMoney = Money(displayValSatang);
    final totalCostMoney = Money(displayCostSatang);
    final totalPnlMoney = Money(displayPnlSatang);
    final pricePnlMoney = Money(displayPricePnlSatang);
    final fxPnlMoney = Money(displayFxPnlSatang);

    // Build portfolio name lookup once instead of scanning inside loops
    final portfolioNameById = {for (final p in portfolios) p.id: p.name};

    // Selected portfolio name label
    String? currentPortfolioName;
    if (_isPortfolioFilterMode && _selectedPortfolioFilter != null) {
      if (_selectedPortfolioFilter == '__unassigned__') {
        currentPortfolioName = isThai ? 'ทั่วไป (ไม่มีพอร์ต)' : 'Unassigned';
      } else {
        currentPortfolioName = portfolioNameById[_selectedPortfolioFilter!] ??
            (isThai ? 'ไม่พบพอร์ต' : 'Unknown');
      }
    }

    final l10n = AppLocalizations.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final totalPnlColor = isTotalProfit ? AppTheme.incomeColor(context) : AppTheme.expenseColor(context);
    final pricePnlColor = displayPricePnlSatang >= 0 ? AppTheme.incomeColor(context) : AppTheme.expenseColor(context);
    final fxPnlColor = displayFxPnlSatang >= 0 ? AppTheme.incomeColor(context) : AppTheme.expenseColor(context);

    final summaryTitle = _isPortfolioFilterMode
        ? (currentPortfolioName != null
            ? (isThai ? 'พอร์ต · $currentPortfolioName' : 'Portfolio · $currentPortfolioName')
            : (l10n?.portfolioValueShort ?? (isThai ? 'มูลค่าพอร์ตรวม' : 'Portfolio Value')))
        : (_selectedCategoryFilter == 'all'
            ? (l10n?.portfolioValueShort ?? (isThai ? 'มูลค่าพอร์ตรวม' : 'Portfolio Value'))
            : '${l10n?.portfolioValueShort ?? (isThai ? 'มูลค่าพอร์ตรวม' : 'Portfolio Value')} · ${_getCategoryName(_selectedCategoryFilter, isThai)}');

    return RefreshIndicator(
      onRefresh: () async {
        setState(() {
          _reloadFuture();
        });
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [
          // 1. Compact Single-Line Portfolio Summary Dashboard
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1A2332) : const Color(0xFFF0FDF4),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark ? const Color(0x2E34D399) : const Color(0xFFBBF7D0),
                width: 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Row 1: Concise title + % return pill
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        summaryTitle,
                        style: TextStyle(
                          fontSize: 12,
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                          height: 1.25,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: totalPnlColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${isTotalProfit ? '+' : ''}${pnlPct.toStringAsFixed(2)}%',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 11.5,
                          color: totalPnlColor,
                          height: 1.25,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),

                // Row 2: Main portfolio value + total P&L amount
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            totalValMoney.format(symbol: '฿'),
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontSize: 23,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.4,
                              height: 1.2,
                            ),
                            maxLines: 1,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${isTotalProfit ? '+' : ''}${totalPnlMoney.format(symbol: '฿')}',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                        color: totalPnlColor,
                        height: 1.25,
                      ),
                      maxLines: 1,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Divider(
                  height: 1,
                  color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
                ),
                const SizedBox(height: 8),

                // Row 3: 3 concise single-line metrics separated by vertical hairlines
                Row(
                  children: [
                    Expanded(
                      child: _CompactSummaryMetric(
                        label: l10n?.portfolioCostShort ?? (isThai ? 'ต้นทุน' : 'Cost'),
                        value: totalCostMoney.format(symbol: '฿'),
                        labelColor: theme.colorScheme.onSurfaceVariant,
                        valueColor: theme.colorScheme.onSurface,
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 24,
                      margin: const EdgeInsets.symmetric(horizontal: 8),
                      color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
                    ),
                    Expanded(
                      child: _CompactSummaryMetric(
                        label: l10n?.portfolioPricePnlShort ?? (isThai ? 'กำไรราคา' : 'Price P&L'),
                        value: '${displayPricePnlSatang >= 0 ? '+' : ''}${pricePnlMoney.format(symbol: '฿')}',
                        labelColor: theme.colorScheme.onSurfaceVariant,
                        valueColor: pricePnlColor,
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 24,
                      margin: const EdgeInsets.symmetric(horizontal: 8),
                      color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
                    ),
                    Expanded(
                      child: _CompactSummaryMetric(
                        label: l10n?.portfolioFxPnlShort ?? (isThai ? 'กำไรค่าเงิน' : 'FX P&L'),
                        value: '${displayFxPnlSatang >= 0 ? '+' : ''}${fxPnlMoney.format(symbol: '฿')}',
                        labelColor: theme.colorScheme.onSurfaceVariant,
                        valueColor: fxPnlColor,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 2. Minimalist Frameless Asset Allocation Donut Chart
          _buildAllocationChart(context, filteredHoldings, portfolios, displayValSatang, isThai),
          const SizedBox(height: 12),

          // 5. Compact 2-Button Control Bar: Portfolio / Category Mode & Sorting
          Row(
            children: [
              // Sliding Pill Switch: Toggle Categories vs Portfolios (matches BudgetScreen switch animation)
              Builder(
                builder: (ctx) {
                  final accentColor = VaultTheme.accent(ctx);
                  final isDark = VaultTheme.isDark(ctx);
                  final secondary = VaultTheme.secondaryText(ctx);
                  return Container(
                    key: const Key('portfolio_mode_switcher'),
                    width: 108,
                    height: 40,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: VaultTheme.surface(ctx),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: VaultTheme.border(ctx).withValues(alpha: isDark ? 0.65 : 0.8),
                        width: 0.75,
                      ),
                    ),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween<double>(end: _isPortfolioFilterMode ? 1.0 : 0.0),
                      duration: const Duration(milliseconds: 240),
                      curve: Curves.easeOutCubic,
                      builder: (_, animValue, _) {
                        return LayoutBuilder(
                          builder: (_, constraints) {
                            final pillWidth = constraints.maxWidth / 2;
                            return Stack(
                              children: [
                                Align(
                                  alignment: Alignment(-1.0 + 2.0 * animValue, 0.0),
                                  child: Container(
                                    width: pillWidth,
                                    height: double.infinity,
                                    decoration: BoxDecoration(
                                      color: accentColor.withValues(alpha: isDark ? 0.24 : 0.15),
                                      borderRadius: BorderRadius.circular(17),
                                    ),
                                  ),
                                ),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Tooltip(
                                        message: isThai ? 'โหมดหมวดหมู่สินทรัพย์' : 'Categories Mode',
                                        child: InkWell(
                                          key: const Key('portfolio_mode_category_btn'),
                                          borderRadius: BorderRadius.circular(17),
                                          onTap: () {
                                            if (_isPortfolioFilterMode) {
                                              setState(() {
                                                _isPortfolioFilterMode = false;
                                                _selectedCategoryFilter = 'all';
                                                _selectedPortfolioFilter = null;
                                              });
                                            }
                                          },
                                          child: Container(
                                            alignment: Alignment.center,
                                            child: Icon(
                                              Icons.category_outlined,
                                              size: 19,
                                              color: Color.lerp(secondary, accentColor, 1.0 - animValue),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Tooltip(
                                        message: isThai ? 'โหมดพอร์ตการลงทุน' : 'Portfolios Mode',
                                        child: InkWell(
                                          key: const Key('portfolio_mode_portfolio_btn'),
                                          borderRadius: BorderRadius.circular(17),
                                          onTap: () {
                                            if (!_isPortfolioFilterMode) {
                                              setState(() {
                                                _isPortfolioFilterMode = true;
                                                _selectedCategoryFilter = 'all';
                                                _selectedPortfolioFilter = null;
                                              });
                                            }
                                          },
                                          child: Container(
                                            alignment: Alignment.center,
                                            child: Icon(
                                              Icons.folder_special_rounded,
                                              size: 19,
                                              color: Color.lerp(secondary, accentColor, animValue),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            );
                          },
                        );
                      },
                    ),
                  );
                },
              ),
              const SizedBox(width: 10),
              // Button 2: Sort
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    side: BorderSide(color: theme.colorScheme.outlineVariant),
                  ),
                  icon: Icon(Icons.sort_rounded, size: 17, color: theme.colorScheme.onSurface),
                  label: Text(
                    '${isThai ? "เรียง" : "Sort"}: ${_getSortName(_selectedSortOption, isThai)}',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.onSurface,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  onPressed: () => _showSortDialog(context, isThai),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Horizontal Filter Chips Row with smooth AnimatedSwitcher
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) {
              return FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0.05, 0),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              );
            },
            child: SingleChildScrollView(
              key: ValueKey<bool>(_isPortfolioFilterMode),
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _isPortfolioFilterMode
                    ? [
                        // Mode A: Portfolios Filter Chips
                        FilterChip(
                          label: Text(isThai ? 'ทุกพอร์ต' : 'All Portfolios'),
                          selected: _selectedPortfolioFilter == null,
                          onSelected: (val) {
                            setState(() => _selectedPortfolioFilter = null);
                          },
                        ),
                        const SizedBox(width: 8),
                        ...portfolios.map((p) {
                          final isSel = _selectedPortfolioFilter == p.id;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: FilterChip(
                              avatar: PortfolioIconHelper.buildPortfolioIcon(p.color, size: 16),
                              label: Text(p.name),
                              selected: isSel,
                              onSelected: (val) {
                                setState(() {
                                  _selectedPortfolioFilter = val ? p.id : null;
                                });
                              },
                            ),
                          );
                        }),
                        FilterChip(
                          label: Text(isThai ? 'ทั่วไป (ไม่มีพอร์ต)' : 'Unassigned'),
                          selected: _selectedPortfolioFilter == '__unassigned__',
                          onSelected: (val) {
                            setState(() {
                              _selectedPortfolioFilter = val ? '__unassigned__' : null;
                            });
                          },
                        ),
                        const SizedBox(width: 8),
                        ActionChip(
                          avatar: const Icon(Icons.add, size: 16),
                          label: Text(isThai ? 'จัดการพอร์ต' : 'Manage'),
                          onPressed: () async {
                            await _showManagePortfoliosDialog(context, ref.read(investmentsDaoProvider), isThai);
                            if (mounted) setState(() {});
                          },
                        ),
                      ]
                    : [
                        // Mode B: Category Filter Chips (ทั้งหมด, หุ้นต่างประเทศ, หุ้นไทย, กองทุน, ทอง, ...)
                        ...availableCategories.map((cat) {
                          final isSel = _selectedCategoryFilter == cat;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: FilterChip(
                              label: Text(_getCategoryName(cat, isThai)),
                              selected: isSel,
                              onSelected: (val) {
                                setState(() {
                                  _selectedCategoryFilter = cat;
                                });
                              },
                            ),
                          );
                        }),
                      ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // 5. Holdings List
          if (filteredHoldings.isNotEmpty) ...[
            Text(
              isThai ? 'รายการสินทรัพย์ (${filteredHoldings.length})' : 'Holdings (${filteredHoldings.length})',
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
          ] else ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Center(
                  child: Column(
                    children: [
                      Icon(Icons.inventory_2_outlined, size: 36, color: theme.colorScheme.primary),
                      const SizedBox(height: 8),
                      Text(
                        filteredUninvestedAssets.isNotEmpty
                            ? (isThai ? 'ยังไม่มีรายการถือครอง (มีสินทรัพย์รอเข้าซื้อด้านล่าง)' : 'No active holdings (see uninvested assets below)')
                            : (isThai ? 'ไม่พบสินทรัพย์ตามตัวกรองนี้' : 'No assets found for this filter'),
                        style: TextStyle(fontWeight: FontWeight.bold, color: theme.colorScheme.onSurface),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],

          ...filteredHoldings.asMap().entries.map((entry) {
            final idx = entry.key;
            final h = entry.value;
            final valMoney = Money(h.currentValueThbSatang);
            final pnlMoney = Money(h.totalUnrealizedGainLossThbSatang);
            final isProfit = h.totalUnrealizedGainLossThbSatang >= 0;
            final itemPct = h.totalCostThbSatang > 0
                ? (h.totalUnrealizedGainLossThbSatang / h.totalCostThbSatang) * 100.0
                : 0.0;

            final currentUnit = h.currentPriceOriginal ??
                (Decimal.fromInt(h.currentPriceOriginalSatang) * Decimal.parse('0.01'));
            final prevUnit = h.previousPriceOriginal;
            final hasPrev = prevUnit != null && prevUnit > Decimal.zero;
            final bool isDailyUp = hasPrev && currentUnit > prevUnit;
            final bool isDailyDown = hasPrev && currentUnit < prevUnit;
            final Color unitCurrentColor = isDailyUp
                ? AppTheme.incomeColor(context)
                : (isDailyDown ? AppTheme.expenseColor(context) : theme.colorScheme.onSurfaceVariant);

            final assetPortfolioName =
                h.asset.portfolioId != null ? portfolioNameById[h.asset.portfolioId!] : null;
            final hasSubPortfolio = assetPortfolioName != null && assetPortfolioName.trim().isNotEmpty;
            final pnlColor = isProfit ? AppTheme.incomeColor(context) : AppTheme.expenseColor(context);

            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => _showHoldingOptions(context, h),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          _buildCompactAssetIcon(theme, h.asset.icon, h.asset.symbol),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                // Line 1: Symbol + Total Value (THB) + Compact Menu (exact 20px height)
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        h.asset.symbol,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 14.5,
                                          color: theme.colorScheme.onSurface,
                                          height: 1.25,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      valMoney.format(symbol: '฿'),
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14.5,
                                        color: theme.colorScheme.onSurface,
                                        fontFeatures: const [FontFeature.tabularFigures()],
                                        height: 1.25,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    PopupMenuButton<String>(
                                      tooltip: l10n?.portfolioRowMoreTooltip ?? (isThai ? 'ตัวเลือกสินทรัพย์' : 'Asset options'),
                                      padding: EdgeInsets.zero,
                                      popUpAnimationStyle: const AnimationStyle(
                                        curve: Curves.easeOutCubic,
                                        reverseCurve: Curves.easeInCubic,
                                        duration: Duration(milliseconds: 200),
                                        reverseDuration: Duration(milliseconds: 150),
                                      ),
                                      child: SizedBox(
                                        width: 22,
                                        height: 20,
                                        child: Center(
                                          child: Icon(
                                            Icons.more_vert,
                                            size: 18,
                                            color: theme.colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ),
                                      onSelected: (val) async {
                                        if (val == 'assign_portfolio') {
                                          await _showAssignPortfolioSheet(context, h.asset);
                                        } else if (val == 'edit') {
                                          final ok = await AssetFormDialog.show(context, assetToEdit: h.asset);
                                          if (ok == true && mounted) _refreshData();
                                        } else if (val == 'buy') {
                                          final ok = await BuySellTradeDialog.show(context, initialAsset: h.asset, initialIsBuy: true);
                                          if (ok == true && mounted) _refreshData();
                                        } else if (val == 'sell') {
                                          final ok = await BuySellTradeDialog.show(context, initialAsset: h.asset, initialIsBuy: false);
                                          if (ok == true && mounted) _refreshData();
                                        } else if (val == 'lots') {
                                          LotInspectionScreen.show(context, h.asset);
                                        }
                                      },
                                      itemBuilder: (ctx) => [
                                        PopupMenuItem(
                                          value: 'assign_portfolio',
                                          child: Row(
                                            children: [
                                              Icon(Icons.folder_special_rounded, size: 18, color: theme.colorScheme.primary),
                                              const SizedBox(width: 8),
                                              Flexible(
                                                child: Text(
                                                  l10n?.portfolioAssignToPortfolio ?? (isThai ? 'จัดเข้าพอร์ตการลงทุน' : 'Assign to Portfolio'),
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        PopupMenuItem(
                                          value: 'edit',
                                          child: Row(
                                            children: [
                                              const Icon(Icons.edit_outlined, size: 18, color: Colors.orange),
                                              const SizedBox(width: 8),
                                              Flexible(
                                                child: Text(
                                                  l10n?.portfolioEditAssetInfo ?? (isThai ? 'แก้ไขข้อมูลสินทรัพย์' : 'Edit Asset Info'),
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        PopupMenuItem(
                                          value: 'buy',
                                          child: Row(
                                            children: [
                                              const Icon(Icons.add_shopping_cart, size: 18, color: Colors.blue),
                                              const SizedBox(width: 8),
                                              Flexible(
                                                child: Text(
                                                  isThai ? 'ซื้อเพิ่ม (Buy)' : 'Buy more (Buy)',
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        PopupMenuItem(
                                          value: 'sell',
                                          child: Row(
                                            children: [
                                              const Icon(Icons.sell, size: 18, color: Colors.green),
                                              const SizedBox(width: 8),
                                              Flexible(
                                                child: Text(
                                                  isThai ? 'ขาย (Sell FIFO)' : 'Sell (Sell FIFO)',
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        PopupMenuItem(
                                          value: 'lots',
                                          child: Row(
                                            children: [
                                              const Icon(Icons.receipt_long, size: 18, color: Colors.purple),
                                              const SizedBox(width: 8),
                                              Flexible(
                                                child: Text(
                                                  isThai ? 'ตรวจสอบ Lot (FIFO)' : 'Inspect Lots (FIFO)',
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),

                                // Line 2: Unit Cost -> Current Price + Unrealized P&L (full row width)
                                Row(
                                  children: [
                                    Expanded(
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: Alignment.centerLeft,
                                        child: hasPrev
                                            ? Text.rich(
                                                TextSpan(
                                                  style: TextStyle(
                                                    fontSize: 11.5,
                                                    color: theme.colorScheme.onSurfaceVariant,
                                                    fontFeatures: const [FontFeature.tabularFigures()],
                                                  ),
                                                  children: [
                                                    TextSpan(text: '${_formatUnitPrice(prevUnit, h.asset.currencyCode)} → '),
                                                    TextSpan(
                                                      text: _formatUnitPrice(currentUnit, h.asset.currencyCode),
                                                      style: TextStyle(
                                                        color: unitCurrentColor,
                                                        fontWeight: FontWeight.w600,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                maxLines: 1,
                                              )
                                            : Text(
                                                '${_formatUnitPrice(currentUnit, h.asset.currencyCode)} ${isThai ? '/ หน่วย' : '/ unit'}',
                                                maxLines: 1,
                                                style: TextStyle(
                                                  fontSize: 11.5,
                                                  color: theme.colorScheme.onSurfaceVariant,
                                                  fontFeatures: const [FontFeature.tabularFigures()],
                                                ),
                                              ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: Alignment.centerRight,
                                        child: Text(
                                          '${isProfit ? '+' : ''}${pnlMoney.format(symbol: '฿')} (${isProfit ? '+' : ''}${itemPct.toStringAsFixed(1)}%)',
                                          maxLines: 1,
                                          style: TextStyle(
                                            fontWeight: FontWeight.w600,
                                            fontSize: 11.5,
                                            color: pnlColor,
                                            fontFeatures: const [FontFeature.tabularFigures()],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),

                                if (hasSubPortfolio) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    assetPortfolioName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (idx < filteredHoldings.length - 1)
                  Divider(
                    height: 1,
                    thickness: 0.7,
                    color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
                  ),
              ],
            );
          }),

          // 5. Uninvested Assets List (Watchlist / 0 units)
          if (filteredUninvestedAssets.isNotEmpty) ...[
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    currentPortfolioName != null
                        ? (isThai
                            ? 'สินทรัพย์รอเข้าซื้อ ($currentPortfolioName) (${filteredUninvestedAssets.length})'
                            : 'Uninvested in $currentPortfolioName (${filteredUninvestedAssets.length})')
                        : (isThai
                            ? 'สินทรัพย์ที่รอเข้าซื้อ (${filteredUninvestedAssets.length})'
                            : 'Watchlist / Uninvested (${filteredUninvestedAssets.length})'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  isThai ? 'ยังไม่มีรายการซื้อในพอร์ต' : 'No purchase records yet',
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ...filteredUninvestedAssets.asMap().entries.map((entry) {
              final idx = entry.key;
              final asset = entry.value;
              final assetPortfolioName =
                  asset.portfolioId != null ? portfolioNameById[asset.portfolioId!] : null;
              final metaParts = <String>[
                if (asset.market != null && asset.market!.isNotEmpty) asset.market!,
                ?assetPortfolioName,
              ];
              final metaSuffix = metaParts.join(' · ');

              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        _buildCompactAssetIcon(theme, asset.icon, asset.symbol),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      asset.symbol,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14.5,
                                        color: theme.colorScheme.onSurface,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  FilledButton.tonal(
                                    style: FilledButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      minimumSize: const Size(0, 28),
                                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    onPressed: () async {
                                      final ok = await BuySellTradeDialog.show(context, initialAsset: asset, initialIsBuy: true);
                                      if (ok == true && mounted) _refreshData();
                                    },
                                    child: Text(isThai ? 'ซื้อ' : 'Buy', style: const TextStyle(fontSize: 12)),
                                  ),
                                  const SizedBox(width: 4),
                                  PopupMenuButton<String>(
                                    tooltip: l10n?.portfolioRowMoreTooltip ?? (isThai ? 'ตัวเลือกสินทรัพย์' : 'Asset options'),
                                    padding: EdgeInsets.zero,
                                    popUpAnimationStyle: const AnimationStyle(
                                      curve: Curves.easeOutCubic,
                                      reverseCurve: Curves.easeInCubic,
                                      duration: Duration(milliseconds: 200),
                                      reverseDuration: Duration(milliseconds: 150),
                                    ),
                                    child: SizedBox(
                                      width: 22,
                                      height: 20,
                                      child: Center(
                                        child: Icon(
                                          Icons.more_vert,
                                          size: 18,
                                          color: theme.colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                          onSelected: (val) async {
                            if (val == 'assign_portfolio') {
                              await _showAssignPortfolioSheet(context, asset);
                            } else if (val == 'edit') {
                              final ok = await AssetFormDialog.show(context, assetToEdit: asset);
                              if (ok == true && mounted) _refreshData();
                            } else if (val == 'delete') {
                              _confirmDeleteAsset(asset);
                            }
                          },
                          itemBuilder: (ctx) => [
                            PopupMenuItem(
                              value: 'assign_portfolio',
                              child: Row(
                                children: [
                                  Icon(Icons.folder_special_rounded, size: 18, color: theme.colorScheme.primary),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      l10n?.portfolioAssignToPortfolio ?? (isThai ? 'จัดเข้าพอร์ตการลงทุน' : 'Assign to Portfolio'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            PopupMenuItem(
                              value: 'edit',
                              child: Row(
                                children: [
                                  const Icon(Icons.edit_outlined, size: 18),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      isThai ? 'แก้ไขข้อมูล' : 'Edit Asset',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Row(
                                children: [
                                  const Icon(Icons.delete_outline, size: 18, color: Colors.red),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      isThai ? 'ลบสินทรัพย์' : 'Delete Asset',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(color: Colors.red),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            ],
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                asset.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              if (metaSuffix.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  metaSuffix,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (idx < filteredUninvestedAssets.length - 1)
                    Divider(
                      height: 1,
                      thickness: 0.7,
                      color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
                    ),
                ],
              );
            }),
          ],

          const SizedBox(height: 12),
          // 6. Add Asset Button at end of list
          Center(
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  side: BorderSide(
                    color: theme.colorScheme.primary.withValues(alpha: 0.5),
                    width: 1.5,
                  ),
                ),
                icon: const Icon(Icons.add_circle_outline, size: 20),
                label: Text(
                  isThai ? 'เพิ่มสินทรัพย์ใหม่' : 'Add New Asset',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5),
                ),
                onPressed: () async {
                  final ok = await AssetFormDialog.show(context, initialPortfolioId: _selectedPortfolioFilter);
                  if (ok == true && mounted) _refreshData();
                },
              ),
            ),
          ),
          const SizedBox(height: 80),
        ],
      ),
    );
  }


  void _showSortDialog(BuildContext context, bool isThai) {
    final sortOptions = ['value_desc', 'value_asc', 'pnl_pct_desc', 'pnl_pct_asc', 'name_asc'];
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                  child: Text(
                    isThai ? 'จัดเรียงลำดับรายการ' : 'Sort Holdings',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ),
                const Divider(),
                ...sortOptions.map((opt) {
                  final isSelected = _selectedSortOption == opt;
                  return ListTile(
                    leading: Icon(
                      isSelected ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                      color: isSelected ? Theme.of(context).colorScheme.primary : Colors.grey,
                    ),
                    title: Text(
                      _getSortName(opt, isThai),
                      style: TextStyle(
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                        color: isSelected ? Theme.of(context).colorScheme.primary : null,
                      ),
                    ),
                    onTap: () {
                      Navigator.pop(ctx);
                      setState(() => _selectedSortOption = opt);
                    },
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildAllocationChart(
    BuildContext context,
    List<PortfolioAssetHolding> holdings,
    List<InvestmentPortfolio> portfolios,
    int totalValue,
    bool isThai,
  ) {
    if (totalValue <= 0) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final groupMap = <String, int>{};
    final labelMap = <String, String>{};

    if (_isPortfolioFilterMode && portfolios.isNotEmpty) {
      final portfolioNameLookup = {for (final p in portfolios) p.id: p.name};
      for (final h in holdings) {
        final pId = h.asset.portfolioId ?? '__unassigned__';
        final name = pId == '__unassigned__'
            ? (isThai ? 'ทั่วไป (ไม่มีพอร์ต)' : 'Unassigned')
            : (portfolioNameLookup[pId] ?? (isThai ? 'ไม่ระบุ' : 'Unknown'));
        groupMap[pId] = (groupMap[pId] ?? 0) + h.currentValueThbSatang;
        labelMap[pId] = name;
      }
    } else {
      for (final h in holdings) {
        final type = h.asset.assetType;
        groupMap[type] = (groupMap[type] ?? 0) + h.currentValueThbSatang;
        labelMap[type] = _assetTypeLabel(type, isThai);
      }
    }

    final sortedEntries = groupMap.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    if (sortedEntries.isEmpty) return const SizedBox.shrink();

    final colors = isDark
        ? const [
            Color(0xFF34D399),
            Color(0xFF60A5FA),
            Color(0xFFFBBF24),
            Color(0xFFA78BFA),
            Color(0xFFFB7185),
            Color(0xFF2DD4BF),
            Color(0xFF818CF8),
          ]
        : const [
            Color(0xFF10B981),
            Color(0xFF3B82F6),
            Color(0xFFF59E0B),
            Color(0xFF8B5CF6),
            Color(0xFFF43F5E),
            Color(0xFF14B8A6),
            Color(0xFF6366F1),
          ];

    final sections = <PieChartSectionData>[];
    for (int i = 0; i < sortedEntries.length; i++) {
      sections.add(
        PieChartSectionData(
          color: colors[i % colors.length],
          value: sortedEntries[i].value.toDouble(),
          showTitle: false,
          radius: 14,
        ),
      );
    }

    final topEntry = sortedEntries.first;
    final topPct = (topEntry.value / totalValue) * 100.0;
    final topLabel = labelMap[topEntry.key] ?? topEntry.key;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _isPortfolioFilterMode && portfolios.isNotEmpty
                ? (l10n?.portfolioGroupAllocationShort ?? (isThai ? 'สัดส่วนตามพอร์ต' : 'Portfolio Allocation'))
                : (l10n?.portfolioAllocationShort ?? (isThai ? 'สัดส่วนสินทรัพย์' : 'Asset Allocation')),
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 12.5,
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox(
                width: 112,
                height: 112,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    PieChart(
                      PieChartData(
                        sections: sections,
                        centerSpaceRadius: 36,
                        sectionsSpace: 2.5,
                        startDegreeOffset: -90,
                      ),
                    ),
                    SizedBox(
                      width: 62,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${topPct.toStringAsFixed(0)}%',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: theme.colorScheme.onSurface,
                              height: 1.1,
                            ),
                            maxLines: 1,
                          ),
                          const SizedBox(height: 1),
                          Text(
                            topLabel,
                            style: TextStyle(
                              fontSize: 10,
                              color: theme.colorScheme.onSurfaceVariant,
                              height: 1.2,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (int i = 0; i < sortedEntries.length; i++) ...[
                      Builder(
                        builder: (context) {
                          final entry = sortedEntries[i];
                          final pct = (entry.value / totalValue) * 100.0;
                          final pctText = pct >= 10
                              ? '${pct.toStringAsFixed(0)}%'
                              : '${pct.toStringAsFixed(1)}%';
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Row(
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: colors[i % colors.length],
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    labelMap[entry.key] ?? entry.key,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: theme.colorScheme.onSurface,
                                      height: 1.25,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  pctText,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: theme.colorScheme.onSurface,
                                    height: 1.25,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _assetTypeLabel(String type, bool isThai) {
    switch (type) {
      case 'thai_stock':
        return isThai ? 'หุ้นไทย' : 'Thai Stock';
      case 'foreign_stock':
        return isThai ? 'หุ้นต่างประเทศ' : 'Foreign Stock';
      case 'etf':
        return 'ETF';
      case 'mutual_fund':
        return isThai ? 'กองทุนรวม' : 'Mutual Fund';
      case 'crypto':
        return isThai ? 'คริปโต' : 'Crypto';
      case 'gold':
        return isThai ? 'ทองคำ' : 'Gold';
      case 'bond':
        return isThai ? 'พันธบัตร/หุ้นกู้' : 'Bond';
      default:
        return type;
    }
  }

  Widget _buildCompactPill(
    BuildContext context, {
    required String label,
    required bool isSelected,
    required Color activeColor,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bgColor = isSelected
        ? activeColor.withValues(alpha: isDark ? 0.24 : 0.14)
        : theme.colorScheme.surfaceContainerHighest.withValues(alpha: isDark ? 0.38 : 0.55);
    final textColor = isSelected ? activeColor : theme.colorScheme.onSurfaceVariant;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: textColor,
          ),
        ),
      ),
    );
  }

  Widget _buildMicroBadge(
    BuildContext context, {
    required String label,
    required Color color,
    bool strongBg = false,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final alpha = strongBg ? (isDark ? 0.24 : 0.14) : (isDark ? 0.18 : 0.11);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: alpha),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKeyValueRow(
    BuildContext context,
    String label,
    String value, {
    Color? valueColor,
  }) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: valueColor ?? theme.colorScheme.onSurface,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRealizedGainLossTab(
    BuildContext context,
    List<RealizedGainLossYearSummary> allSummaries,
    bool isThai,
  ) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final isDark = theme.brightness == Brightness.dark;

    if (allSummaries.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            l10n?.invRealizedEmpty ??
                (isThai
                    ? 'ยังไม่มีประวัติกำไร/ขาดทุนที่รับรู้แล้ว (ยังไม่มีการขายสินทรัพย์)'
                    : 'No realized gain/loss history yet (no sell trades)'),
            textAlign: TextAlign.center,
            style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
      );
    }

    final int? effectiveYear = (_selectedRealizedYear != null &&
            allSummaries.any((y) => y.year == _selectedRealizedYear))
        ? _selectedRealizedYear
        : null;

    final displayedSummaries = effectiveYear == null
        ? allSummaries
        : allSummaries.where((y) => y.year == effectiveYear).toList();

    final sumNetSatang = displayedSummaries.fold<int>(0, (s, y) => s + y.totalRealizedGainLossThbSatang);
    final sumPriceSatang = displayedSummaries.fold<int>(0, (s, y) => s + y.totalPriceGainLossThbSatang);
    final sumFxSatang = displayedSummaries.fold<int>(0, (s, y) => s + y.totalFxGainLossThbSatang);
    final sumFeeSatang = displayedSummaries.fold<int>(0, (s, y) => s + y.totalFeeThbSatang);
    final sumSalesSatang = displayedSummaries.fold<int>(0, (s, y) => s + y.totalSellPriceThbSatang);
    final sumCostSoldSatang = displayedSummaries.fold<int>(0, (s, y) => s + y.totalCostThbSatang);
    final sumBoughtSatang = displayedSummaries.fold<int>(0, (s, y) => s + y.totalBuyCostThbSatang);
    final hairlineColor = theme.colorScheme.outlineVariant.withValues(alpha: isDark ? 0.45 : 0.65);

    return RefreshIndicator(
      onRefresh: () async => _refreshData(),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            children: [
              _buildRealizedHeroCard(
                context,
                isThai: isThai,
                l10n: l10n,
                effectiveYear: effectiveYear,
                netSatang: sumNetSatang,
                salesSatang: sumSalesSatang,
                costSoldSatang: sumCostSoldSatang,
                boughtSatang: sumBoughtSatang,
                priceSatang: sumPriceSatang,
                fxSatang: sumFxSatang,
                feeSatang: sumFeeSatang,
              ),
              if (allSummaries.length > 1) ...[
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildCompactPill(
                        context,
                        label: l10n?.invRealizedAllYears ?? (isThai ? 'ทุกปี' : 'All Years'),
                        isSelected: effectiveYear == null,
                        activeColor: theme.colorScheme.primary,
                        onTap: () => setState(() => _selectedRealizedYear = null),
                      ),
                      const SizedBox(width: 6),
                      ...allSummaries.map((y) {
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: _buildCompactPill(
                            context,
                            label: '${y.year}',
                            isSelected: effectiveYear == y.year,
                            activeColor: theme.colorScheme.primary,
                            onTap: () => setState(() => _selectedRealizedYear = y.year),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              ...displayedSummaries.asMap().entries.map((entry) {
                return Padding(
                  padding: EdgeInsets.only(bottom: entry.key == displayedSummaries.length - 1 ? 0 : 18),
                  child: _buildRealizedYearSection(
                    context,
                    entry.value,
                    isThai: isThai,
                    l10n: l10n,
                    hairlineColor: hairlineColor,
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRealizedHeroCard(
    BuildContext context, {
    required bool isThai,
    required AppLocalizations? l10n,
    required int? effectiveYear,
    required int netSatang,
    required int salesSatang,
    required int costSoldSatang,
    required int boughtSatang,
    required int priceSatang,
    required int fxSatang,
    required int feeSatang,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isProfit = netSatang >= 0;
    final netColor = isProfit ? AppTheme.incomeColor(context) : AppTheme.expenseColor(context);
    final priceColor = priceSatang >= 0 ? AppTheme.incomeColor(context) : AppTheme.expenseColor(context);
    final fxColor = fxSatang >= 0 ? AppTheme.incomeColor(context) : AppTheme.expenseColor(context);

    final heroBg = isProfit
        ? (isDark ? const Color(0xFF1A2332) : const Color(0xFFF0FDF4))
        : (isDark ? const Color(0xFF281C20) : const Color(0xFFFEF2F2));
    final heroBorder = isProfit
        ? (isDark ? const Color(0x2E34D399) : const Color(0xFFBBF7D0))
        : (isDark ? const Color(0x2EF87171) : const Color(0xFFFECACA));

    final titleText = effectiveYear == null
        ? (l10n?.invRealizedCumulativeTitle ?? (isThai ? 'กำไร/ขาดทุนรับรู้สะสม' : 'Cumulative Realized P&L'))
        : (isThai
            ? 'ปีภาษี ค.ศ. $effectiveYear (พ.ศ. ${effectiveYear + 543})'
            : 'Tax Year $effectiveYear');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: heroBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: heroBorder, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  titleText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    '${isProfit ? '+' : ''}${Money(netSatang).format(symbol: '฿')}',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: netColor,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Divider(
            height: 1,
            thickness: 0.7,
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _CompactSummaryMetric(
                  label: l10n?.invRealizedTotalSales ?? (isThai ? 'ยอดขายรวม' : 'Total Sales'),
                  value: Money(salesSatang).format(symbol: '฿'),
                  labelColor: theme.colorScheme.onSurfaceVariant,
                  valueColor: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _CompactSummaryMetric(
                  label: l10n?.invRealizedCostSold ?? (isThai ? 'ต้นทุนที่ขาย' : 'Cost Sold'),
                  value: Money(costSoldSatang).format(symbol: '฿'),
                  labelColor: theme.colorScheme.onSurfaceVariant,
                  valueColor: theme.colorScheme.onSurface,
                ),
              ),
              if (boughtSatang > 0) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: _CompactSummaryMetric(
                    label: l10n?.invRealizedBoughtThisYear ?? (isThai ? 'ซื้อเพิ่ม' : 'Bought'),
                    value: Money(boughtSatang).format(symbol: '฿'),
                    labelColor: theme.colorScheme.onSurfaceVariant,
                    valueColor: theme.colorScheme.secondary,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Text.rich(
            TextSpan(
              style: TextStyle(
                fontSize: 11,
                color: theme.colorScheme.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
              children: [
                TextSpan(text: '${l10n?.invRealizedPricePnl ?? (isThai ? 'กำไรราคา' : 'Price P&L')}: '),
                TextSpan(
                  text: '${priceSatang >= 0 ? '+' : ''}${Money(priceSatang).format(symbol: '฿')}',
                  style: TextStyle(fontWeight: FontWeight.w600, color: priceColor),
                ),
                const TextSpan(text: '  ·  FX: '),
                TextSpan(
                  text: '${fxSatang >= 0 ? '+' : ''}${Money(fxSatang).format(symbol: '฿')}',
                  style: TextStyle(fontWeight: FontWeight.w600, color: fxColor),
                ),
                if (feeSatang > 0)
                  TextSpan(
                    text:
                        '  ·  ${l10n?.invRealizedFee ?? (isThai ? 'ค่าธรรมเนียม' : 'Fee')}: ${Money(feeSatang).format(symbol: '฿')}',
                  ),
              ],
            ),
            softWrap: true,
          ),
        ],
      ),
    );
  }

  Widget _buildRealizedYearSection(
    BuildContext context,
    RealizedGainLossYearSummary y, {
    required bool isThai,
    required AppLocalizations? l10n,
    required Color hairlineColor,
  }) {
    final theme = Theme.of(context);
    final isProfit = y.totalRealizedGainLossThbSatang >= 0;
    final netColor = isProfit ? AppTheme.incomeColor(context) : AppTheme.expenseColor(context);
    final totalSalesLabel = l10n?.invRealizedTotalSales ?? (isThai ? 'ยอดขายรวม' : 'Total Sales');
    final costSoldLabel = l10n?.invRealizedCostSold ?? (isThai ? 'ต้นทุนที่ขาย' : 'Cost Sold');
    final boughtLabel = l10n?.invRealizedBoughtThisYear ?? (isThai ? 'ซื้อเพิ่ม' : 'Bought');
    final priceLabel = l10n?.invRealizedPricePnl ?? (isThai ? 'กำไรราคา' : 'Price P&L');
    final fxLabel = l10n?.invRealizedFxPnl ?? (isThai ? 'กำไร FX' : 'FX P&L');
    final feeLabel = l10n?.invRealizedFee ?? (isThai ? 'ค่าธรรมเนียม' : 'Fee');

    final subParts = <String>[
      '$totalSalesLabel ${Money(y.totalSellPriceThbSatang).format(symbol: '฿')}',
      '$costSoldLabel ${Money(y.totalCostThbSatang).format(symbol: '฿')}',
      if (y.totalBuyCostThbSatang > 0) '$boughtLabel ${Money(y.totalBuyCostThbSatang).format(symbol: '฿')}',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.calendar_today_rounded, size: 15, color: theme.colorScheme.primary),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                isThai ? 'ปีภาษี ค.ศ. ${y.year} (พ.ศ. ${y.year + 543})' : 'Tax Year ${y.year}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 150),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: _buildMicroBadge(
                  context,
                  label: '${isProfit ? '+' : ''}${Money(y.totalRealizedGainLossThbSatang).format(symbol: '฿')}',
                  color: netColor,
                  strongBg: true,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          subParts.join(' · '),
          softWrap: true,
          style: TextStyle(
            fontSize: 11.5,
            color: theme.colorScheme.onSurfaceVariant,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 8),
        Divider(height: 1, thickness: 0.7, color: hairlineColor),
        ...y.assetSummaries.asMap().entries.map((entry) {
          final idx = entry.key;
          final a = entry.value;
          final isAssetProfit = a.realizedGainLossThbSatang >= 0;
          final assetNetColor = isAssetProfit ? AppTheme.incomeColor(context) : AppTheme.expenseColor(context);

          String netQtyStr;
          if (a.quantityBought > Decimal.zero && a.quantitySold > Decimal.zero) {
            netQtyStr = isThai ? 'ซื้อ ${a.quantityBought} · ขาย ${a.quantitySold}' : 'Buy ${a.quantityBought} · Sell ${a.quantitySold}';
          } else if (a.quantitySold > Decimal.zero) {
            netQtyStr = isThai ? 'ขาย ${a.quantitySold} หน่วย' : 'Sell ${a.quantitySold} units';
          } else {
            netQtyStr = isThai ? 'ซื้อ ${a.quantityBought} หน่วย' : 'Buy ${a.quantityBought} units';
          }

          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Theme(
                data: theme.copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                  childrenPadding: const EdgeInsets.fromLTRB(46, 0, 8, 10),
                  dense: true,
                  leading: _buildCompactAssetIcon(theme, a.asset.icon, a.asset.symbol),
                  title: Text(
                    a.asset.symbol,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  subtitle: Text(
                    netQtyStr,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  trailing: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 130),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: a.quantitySold > Decimal.zero
                          ? Text(
                              '${isAssetProfit ? '+' : ''}${Money(a.realizedGainLossThbSatang).format(symbol: '฿')}',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                                color: assetNetColor,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            )
                          : Text(
                              isThai ? 'ซื้อเข้า' : 'Bought',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                    ),
                  ),
                  children: [
                    if (a.quantitySold > Decimal.zero) ...[
                      _buildKeyValueRow(context, totalSalesLabel, Money(a.totalSellPriceThbSatang).format(symbol: '฿')),
                      _buildKeyValueRow(context, costSoldLabel, Money(a.totalCostThbSatang).format(symbol: '฿')),
                      _buildKeyValueRow(
                        context,
                        priceLabel,
                        '${a.priceGainLossThbSatang >= 0 ? '+' : ''}${Money(a.priceGainLossThbSatang).format(symbol: '฿')}',
                        valueColor: a.priceGainLossThbSatang >= 0
                            ? AppTheme.incomeColor(context)
                            : AppTheme.expenseColor(context),
                      ),
                      _buildKeyValueRow(
                        context,
                        fxLabel,
                        '${a.fxGainLossThbSatang >= 0 ? '+' : ''}${Money(a.fxGainLossThbSatang).format(symbol: '฿')}',
                        valueColor: a.fxGainLossThbSatang >= 0
                            ? AppTheme.incomeColor(context)
                            : AppTheme.expenseColor(context),
                      ),
                      if (a.feeThbSatang > 0)
                        _buildKeyValueRow(context, feeLabel, Money(a.feeThbSatang).format(symbol: '฿')),
                    ],
                    if (a.quantityBought > Decimal.zero)
                      _buildKeyValueRow(
                        context,
                        boughtLabel,
                        Money(a.totalBuyCostThbSatang).format(symbol: '฿'),
                        valueColor: theme.colorScheme.secondary,
                      ),
                    const SizedBox(height: 4),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        ),
                        icon: Icon(Icons.receipt_long_rounded, size: 15, color: theme.colorScheme.primary),
                        label: Text(
                          l10n?.invRealizedViewFifoLots ?? (isThai ? 'ดู Lot FIFO' : 'View FIFO Lots'),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                        onPressed: () => LotInspectionScreen.show(context, a.asset),
                      ),
                    ),
                  ],
                ),
              ),
              if (idx < y.assetSummaries.length - 1)
                Divider(height: 1, indent: 48, thickness: 0.6, color: hairlineColor),
            ],
          );
        }),
      ],
    );
  }

  Widget _buildTradeHistoryTab(
    BuildContext context,
    List<InvestmentTradeRecord> allTrades,
    bool isThai,
  ) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final isDark = theme.brightness == Brightness.dark;

    if (allTrades.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.swap_horiz, size: 60, color: theme.colorScheme.onSurfaceVariant),
              const SizedBox(height: 12),
              Text(
                isThai ? 'ยังไม่มีประวัติการซื้อ-ขายสินทรัพย์' : 'No trade history yet',
                style: TextStyle(fontSize: 15, color: theme.colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                icon: const Icon(Icons.add),
                label: Text(l10n?.invTradeRecordAction ?? (isThai ? 'บันทึก ซื้อ / ขาย' : 'Record Trade')),
                onPressed: () async {
                  final ok = await BuySellTradeDialog.show(context);
                  if (ok == true && mounted) _refreshData();
                },
              ),
            ],
          ),
        ),
      );
    }

    final totalCount = allTrades.length;
    final buyCount = allTrades.where((t) => t.tradeType == 'buy').length;
    final sellCount = allTrades.where((t) => t.tradeType == 'sell').length;
    final query = _tradeSearchController.text.trim().toLowerCase();

    final filteredTrades = allTrades.where((t) {
      if (_tradeTypeFilter != 'all' && t.tradeType != _tradeTypeFilter) {
        return false;
      }
      if (query.isNotEmpty) {
        final sym = (t.asset?.symbol ?? '').toLowerCase();
        final name = (t.asset?.name ?? '').toLowerCase();
        final acc = (t.accountName ?? '').toLowerCase();
        final note = (t.note ?? '').toLowerCase();
        if (!sym.contains(query) && !name.contains(query) && !acc.contains(query) && !note.contains(query)) {
          return false;
        }
      }
      return true;
    }).toList();

    final hairlineColor = theme.colorScheme.outlineVariant.withValues(alpha: isDark ? 0.45 : 0.65);

    return RefreshIndicator(
      onRefresh: () async => _refreshData(),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: Column(
            children: [
              // 1. Top Mode Switch (By Date vs By Asset) + Search + Add Trade
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 10, 4),
                child: Row(
                  children: [
                    Flexible(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: isDark ? 0.45 : 0.65),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _buildSegmentedModeOption(
                                  context,
                                  label: l10n?.invTradeGroupByTime ?? (isThai ? 'ตามเวลา' : 'By Date'),
                                  icon: Icons.schedule_rounded,
                                  isSelected: !_groupTradesByAsset,
                                  onTap: () => setState(() => _groupTradesByAsset = false),
                                ),
                                const SizedBox(width: 2),
                                _buildSegmentedModeOption(
                                  context,
                                  label: l10n?.invTradeGroupByAsset ?? (isThai ? 'ตามสินทรัพย์' : 'By Asset'),
                                  icon: Icons.layers_outlined,
                                  isSelected: _groupTradesByAsset,
                                  onTap: () => setState(() => _groupTradesByAsset = true),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        _isTradeSearchExpanded ? Icons.close : Icons.search_rounded,
                        size: 21,
                        color: (_isTradeSearchExpanded || _tradeSearchController.text.isNotEmpty)
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                      tooltip: isThai ? 'ค้นหา' : 'Search',
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        setState(() {
                          _isTradeSearchExpanded = !_isTradeSearchExpanded;
                          if (!_isTradeSearchExpanded && _tradeSearchController.text.isNotEmpty) {
                            _tradeSearchController.clear();
                          }
                        });
                      },
                    ),
                    IconButton(
                      icon: Icon(Icons.add_circle_outline_rounded, size: 22, color: theme.colorScheme.primary),
                      tooltip: l10n?.invTradeRecordAction ?? (isThai ? 'บันทึก ซื้อ / ขาย' : 'Record Trade'),
                      visualDensity: VisualDensity.compact,
                      onPressed: () async {
                        final ok = await BuySellTradeDialog.show(context);
                        if (ok == true && mounted) _refreshData();
                      },
                    ),
                  ],
                ),
              ),

              // 2. Type Filter Pills
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _buildCompactPill(
                          context,
                          label: '${l10n?.invTradeFilterAll ?? (isThai ? 'ทั้งหมด' : 'All')} ($totalCount)',
                          isSelected: _tradeTypeFilter == 'all',
                          activeColor: theme.colorScheme.primary,
                          onTap: () => setState(() => _tradeTypeFilter = 'all'),
                        ),
                        const SizedBox(width: 6),
                        _buildCompactPill(
                          context,
                          label: '${l10n?.invTradeFilterBuy ?? (isThai ? 'ซื้อ' : 'Buy')} ($buyCount)',
                          isSelected: _tradeTypeFilter == 'buy',
                          activeColor: AppTheme.incomeColor(context),
                          onTap: () => setState(() => _tradeTypeFilter = 'buy'),
                        ),
                        const SizedBox(width: 6),
                        _buildCompactPill(
                          context,
                          label: '${l10n?.invTradeFilterSell ?? (isThai ? 'ขาย' : 'Sell')} ($sellCount)',
                          isSelected: _tradeTypeFilter == 'sell',
                          activeColor: theme.colorScheme.tertiary,
                          onTap: () => setState(() => _tradeTypeFilter = 'sell'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // 3. Expandable Search Bar
              AnimatedSize(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeInOut,
                child: (_isTradeSearchExpanded || _tradeSearchController.text.isNotEmpty)
                    ? Padding(
                        padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
                        child: TextField(
                          controller: _tradeSearchController,
                          autofocus: _isTradeSearchExpanded,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            hintText: l10n?.invTradeSearchHint ??
                                (isThai ? 'ค้นหาชื่อหุ้น หรือบัญชี...' : 'Search symbol, asset, or account...'),
                            prefixIcon: const Icon(Icons.search, size: 20),
                            suffixIcon: _tradeSearchController.text.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.clear, size: 18),
                                    onPressed: () {
                                      setState(() => _tradeSearchController.clear());
                                    },
                                  )
                                : null,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),

              // 4. Trade List (By Date or By Asset)
              Expanded(
                child: filteredTrades.isEmpty
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          SizedBox(
                            height: 220,
                            child: Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.search_off_rounded, size: 48, color: theme.colorScheme.onSurfaceVariant),
                                  const SizedBox(height: 10),
                                  Text(
                                    l10n?.invTradeNoMatch ??
                                        (isThai ? 'ไม่พบรายการซื้อ-ขายที่ตรงกับเงื่อนไข' : 'No matching trade records'),
                                    style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      )
                    : _groupTradesByAsset
                        ? _buildTradesGroupedByAssetList(
                            context,
                            filteredTrades,
                            isThai: isThai,
                            l10n: l10n,
                            hairlineColor: hairlineColor,
                          )
                        : _buildTradesGroupedByMonthList(
                            context,
                            filteredTrades,
                            isThai: isThai,
                            l10n: l10n,
                            hairlineColor: hairlineColor,
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSegmentedModeOption(
    BuildContext context, {
    required String label,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isSelected ? theme.colorScheme.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: isSelected ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected ? theme.colorScheme.onSurface : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTradesGroupedByMonthList(
    BuildContext context,
    List<InvestmentTradeRecord> trades, {
    required bool isThai,
    required AppLocalizations? l10n,
    required Color hairlineColor,
  }) {
    final theme = Theme.of(context);
    final grouped = <DateTime, List<InvestmentTradeRecord>>{};
    for (final t in trades) {
      final local = t.tradeDate.toLocal();
      final key = DateTime(local.year, local.month);
      grouped.putIfAbsent(key, () => []).add(t);
    }
    for (final list in grouped.values) {
      list.sort((a, b) => b.tradeDate.compareTo(a.tradeDate));
    }
    final sortedMonths = grouped.keys.toList()..sort((a, b) => b.compareTo(a));
    final monthFmt = DateFormat('MMMM yyyy', isThai ? 'th_TH' : 'en_US');

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
      itemCount: sortedMonths.length,
      itemBuilder: (context, mIdx) {
        final monthKey = sortedMonths[mIdx];
        final monthTrades = grouped[monthKey]!;
        final buySumSatang = monthTrades.where((t) => t.tradeType == 'buy').fold<int>(0, (s, t) => s + t.totalThbSatang);
        final sellSumSatang = monthTrades.where((t) => t.tradeType == 'sell').fold<int>(0, (s, t) => s + t.totalThbSatang);

        final countLabel = l10n?.invTradeCountLabel(monthTrades.length) ??
            (isThai ? '${monthTrades.length} รายการ' : '${monthTrades.length} trades');

        final summaryParts = <String>[];
        if (buySumSatang > 0) {
          summaryParts.add('${isThai ? 'ซื้อ' : 'Buy'} ${Money(buySumSatang).format(symbol: '฿')}');
        }
        if (sellSumSatang > 0) {
          summaryParts.add('${isThai ? 'ขาย' : 'Sell'} ${Money(sellSumSatang).format(symbol: '฿')}');
        }

        return Padding(
          padding: EdgeInsets.only(bottom: mIdx == sortedMonths.length - 1 ? 0 : 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(2, 6, 2, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${monthFmt.format(monthKey)} · $countLabel',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    if (summaryParts.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 185),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Text(
                            summaryParts.join(' · '),
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.onSurfaceVariant,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Divider(height: 1, thickness: 0.7, color: hairlineColor),
              ...monthTrades.asMap().entries.map((entry) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildCompactTradeRow(
                      context,
                      entry.value,
                      isThai: isThai,
                      showAssetIdentity: true,
                    ),
                    if (entry.key < monthTrades.length - 1)
                      Divider(height: 1, indent: 48, thickness: 0.6, color: hairlineColor),
                  ],
                );
              }),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTradesGroupedByAssetList(
    BuildContext context,
    List<InvestmentTradeRecord> trades, {
    required bool isThai,
    required AppLocalizations? l10n,
    required Color hairlineColor,
  }) {
    final theme = Theme.of(context);
    final grouped = <String, List<InvestmentTradeRecord>>{};
    for (final t in trades) {
      final key = t.asset?.id ?? '__unknown__';
      grouped.putIfAbsent(key, () => []).add(t);
    }

    final entries = grouped.entries.map((e) {
      final list = List<InvestmentTradeRecord>.from(e.value)
        ..sort((a, b) => b.tradeDate.compareTo(a.tradeDate));
      return MapEntry(e.key, list);
    }).toList()
      ..sort((a, b) => b.value.first.tradeDate.compareTo(a.value.first.tradeDate));

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
      itemCount: entries.length,
      itemBuilder: (context, gIdx) {
        final groupTrades = entries[gIdx].value;
        final asset = groupTrades.first.asset;
        final symbol = asset?.symbol ?? 'ASSET';
        final buys = groupTrades.where((t) => t.tradeType == 'buy').length;
        final sells = groupTrades.where((t) => t.tradeType == 'sell').length;
        final boughtSatang = groupTrades.where((t) => t.tradeType == 'buy').fold<int>(0, (s, t) => s + t.totalThbSatang);
        final realizedTrades = groupTrades.where((t) => t.tradeType == 'sell' && t.realizedGainLossThbSatang != null);
        final hasRealized = realizedTrades.isNotEmpty;
        final netRealizedSatang = realizedTrades.fold<int>(0, (s, t) => s + (t.realizedGainLossThbSatang ?? 0));

        final countParts = <String>[
          if (buys > 0) '${isThai ? 'ซื้อ' : 'Buy'} $buys',
          if (sells > 0) '${isThai ? 'ขาย' : 'Sell'} $sells',
        ];
        final realizedColor = netRealizedSatang >= 0
            ? AppTheme.incomeColor(context)
            : AppTheme.expenseColor(context);

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Theme(
              data: theme.copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                initiallyExpanded: gIdx == 0,
                tilePadding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                childrenPadding: EdgeInsets.zero,
                dense: true,
                leading: _buildCompactAssetIcon(theme, asset?.icon, symbol),
                title: Row(
                  children: [
                    Flexible(
                      child: Text(
                        symbol,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14.5,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                    if (asset?.currencyCode != null && asset!.currencyCode != 'THB') ...[
                      const SizedBox(width: 6),
                      _buildMicroBadge(
                        context,
                        label: asset.currencyCode,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ],
                ),
                subtitle: Text(
                  countParts.join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: theme.colorScheme.onSurfaceVariant),
                ),
                trailing: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 135),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: hasRealized
                        ? Text(
                            '${netRealizedSatang >= 0 ? '+' : ''}${Money(netRealizedSatang).format(symbol: '฿')}',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                              color: realizedColor,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          )
                        : Text(
                            Money(boughtSatang).format(symbol: '฿'),
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                              color: theme.colorScheme.onSurface,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                  ),
                ),
                children: [
                  if (asset != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(48, 0, 4, 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              asset.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            ),
                            icon: Icon(Icons.receipt_long_rounded, size: 14, color: theme.colorScheme.primary),
                            label: Text(
                              l10n?.invRealizedViewFifoLots ?? (isThai ? 'ดู Lot FIFO' : 'View FIFO Lots'),
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: theme.colorScheme.primary,
                              ),
                            ),
                            onPressed: () => LotInspectionScreen.show(context, asset),
                          ),
                        ],
                      ),
                    ),
                  ...groupTrades.asMap().entries.map((entry) {
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(left: 10),
                          child: _buildCompactTradeRow(
                            context,
                            entry.value,
                            isThai: isThai,
                            showAssetIdentity: false,
                          ),
                        ),
                        if (entry.key < groupTrades.length - 1)
                          Divider(height: 1, indent: 52, thickness: 0.6, color: hairlineColor),
                      ],
                    );
                  }),
                ],
              ),
            ),
            if (gIdx < entries.length - 1)
              Divider(height: 1, thickness: 0.7, color: hairlineColor),
          ],
        );
      },
    );
  }

  Widget _buildCompactTradeRow(
    BuildContext context,
    InvestmentTradeRecord trade, {
    required bool isThai,
    required bool showAssetIdentity,
  }) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final isBuy = trade.tradeType == 'buy';
    final symbol = trade.asset?.symbol ?? 'ASSET';
    final buyColor = AppTheme.incomeColor(context);
    final sellColor = theme.colorScheme.tertiary;
    final badgeColor = isBuy ? buyColor : sellColor;
    final hasRealizedPnl = !isBuy && trade.realizedGainLossThbSatang != null;
    final isRealizedProfit = (trade.realizedGainLossThbSatang ?? 0) >= 0;
    final pnlColor = isRealizedProfit ? AppTheme.incomeColor(context) : AppTheme.expenseColor(context);

    final currSym = trade.currencyCode == 'THB' ? '฿' : (trade.currencyCode == 'USD' ? '\$' : '${trade.currencyCode} ');
    final priceText = trade.pricePerUnitOriginal != null
        ? '$currSym${trade.pricePerUnitOriginal}'
        : Money(trade.priceOriginalSatang).format(symbol: currSym);

    final shortDate = showAssetIdentity
        ? DateFormat('d MMM · HH:mm', isThai ? 'th_TH' : 'en_US').format(trade.tradeDate.toLocal())
        : DateFormat('d MMM yyyy · HH:mm', isThai ? 'th_TH' : 'en_US').format(trade.tradeDate.toLocal());

    final subtitleParts = <String>[
      '${trade.quantity} ${isThai ? 'หน่วย' : 'units'} @ $priceText',
      if (showAssetIdentity) shortDate,
      if (trade.accountName != null && trade.accountName!.trim().isNotEmpty) trade.accountName!,
    ];

    final microBadges = <Widget>[];
    if (hasRealizedPnl) {
      final val = trade.realizedGainLossThbSatang!;
      microBadges.add(
        _buildMicroBadge(
          context,
          label:
              '${isRealizedProfit ? (isThai ? 'กำไร +' : 'Profit +') : (isThai ? 'ขาดทุน ' : 'Loss ')}${Money(val).format(symbol: '฿')}',
          color: pnlColor,
          strongBg: true,
        ),
      );
    }
    if (trade.currencyCode != 'THB') {
      microBadges.add(
        _buildMicroBadge(
          context,
          label: '${isThai ? 'เรต' : 'Rate'} ${trade.fxRate}',
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    }
    if (trade.feeThbSatang > 0) {
      microBadges.add(
        _buildMicroBadge(
          context,
          label: '${l10n?.invRealizedFee ?? (isThai ? 'ค่าธรรมเนียม' : 'Fee')} ${Money(trade.feeThbSatang).format(symbol: '฿')}',
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    }

    final leadingWidget = showAssetIdentity
        ? _buildCompactAssetIcon(theme, trade.asset?.icon, symbol)
        : Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: badgeColor.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              isBuy ? Icons.south_west_rounded : Icons.north_east_rounded,
              size: 16,
              color: badgeColor,
            ),
          );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => _showTradeActionSheet(context, trade, isThai),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              leadingWidget,
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            showAssetIdentity ? symbol : shortDate,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: showAssetIdentity ? 14 : 13,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        _buildMicroBadge(
                          context,
                          label: isBuy
                              ? (l10n?.invTradeFilterBuy ?? (isThai ? 'ซื้อ' : 'Buy'))
                              : (l10n?.invTradeFilterSell ?? (isThai ? 'ขาย' : 'Sell')),
                          color: badgeColor,
                          strongBg: true,
                        ),
                        if (showAssetIdentity &&
                            trade.asset?.currencyCode != null &&
                            trade.asset!.currencyCode != 'THB') ...[
                          const SizedBox(width: 4),
                          _buildMicroBadge(
                            context,
                            label: trade.asset!.currencyCode,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitleParts.join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (microBadges.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: microBadges,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 120),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    isBuy ? '-${Money(trade.totalThbSatang).format(symbol: '฿')}' : '+${Money(trade.totalThbSatang).format(symbol: '฿')}',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                      color: isBuy ? theme.colorScheme.primary : AppTheme.incomeColor(context),
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showTradeActionSheet(
    BuildContext context,
    InvestmentTradeRecord trade,
    bool isThai,
  ) async {
    final l10n = AppLocalizations.of(context);
    final isBuy = trade.tradeType == 'buy';
    final symbol = trade.asset?.symbol ?? 'ASSET';
    final fullDate = DateFormat('d MMM yyyy, HH:mm', isThai ? 'th_TH' : 'en_US').format(trade.tradeDate.toLocal());
    final currSym = trade.currencyCode == 'THB' ? '฿' : (trade.currencyCode == 'USD' ? '\$' : '${trade.currencyCode} ');
    final priceText = trade.pricePerUnitOriginal != null
        ? '$currSym${trade.pricePerUnitOriginal}'
        : Money(trade.priceOriginalSatang).format(symbol: currSym);

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (sheetCtx) {
        final sheetTheme = Theme.of(sheetCtx);
        final maxSheetHeight = MediaQuery.sizeOf(sheetCtx).height * 0.78;
        final badgeColor = isBuy ? AppTheme.incomeColor(sheetCtx) : sheetTheme.colorScheme.tertiary;

        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxSheetHeight),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _buildCompactAssetIcon(sheetTheme, trade.asset?.icon, symbol),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    symbol,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                _buildMicroBadge(
                                  sheetCtx,
                                  label: isBuy
                                      ? (l10n?.invTradeFilterBuy ?? (isThai ? 'ซื้อ' : 'Buy'))
                                      : (l10n?.invTradeFilterSell ?? (isThai ? 'ขาย' : 'Sell')),
                                  color: badgeColor,
                                  strongBg: true,
                                ),
                              ],
                            ),
                            Text(
                              fullDate,
                              style: TextStyle(fontSize: 12, color: sheetTheme.colorScheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        isBuy
                            ? '-${Money(trade.totalThbSatang).format(symbol: '฿')}'
                            : '+${Money(trade.totalThbSatang).format(symbol: '฿')}',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                          color: isBuy ? sheetTheme.colorScheme.primary : AppTheme.incomeColor(sheetCtx),
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: sheetTheme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: [
                        _buildKeyValueRow(
                          sheetCtx,
                          isThai ? 'จำนวนและราคา' : 'Quantity @ Price',
                          '${trade.quantity} @ $priceText',
                        ),
                        if (trade.accountName != null && trade.accountName!.isNotEmpty)
                          _buildKeyValueRow(sheetCtx, isThai ? 'บัญชี' : 'Account', trade.accountName!),
                        if (trade.currencyCode != 'THB')
                          _buildKeyValueRow(sheetCtx, isThai ? 'อัตราแลกเปลี่ยน' : 'FX Rate', '${trade.fxRate}'),
                        if (trade.feeThbSatang > 0)
                          _buildKeyValueRow(
                            sheetCtx,
                            l10n?.invRealizedFee ?? (isThai ? 'ค่าธรรมเนียม' : 'Fee'),
                            Money(trade.feeThbSatang).format(symbol: '฿'),
                          ),
                        if (!isBuy && trade.realizedGainLossThbSatang != null)
                          _buildKeyValueRow(
                            sheetCtx,
                            l10n?.realizedPnl ?? (isThai ? 'กำไร/ขาดทุน' : 'Realized P&L'),
                            '${trade.realizedGainLossThbSatang! >= 0 ? '+' : ''}${Money(trade.realizedGainLossThbSatang!).format(symbol: '฿')}',
                            valueColor: trade.realizedGainLossThbSatang! >= 0
                                ? AppTheme.incomeColor(sheetCtx)
                                : AppTheme.expenseColor(sheetCtx),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (trade.asset != null)
                    ListTile(
                      visualDensity: VisualDensity.compact,
                      leading: Icon(Icons.receipt_long_rounded, color: sheetTheme.colorScheme.primary),
                      title: Text(
                        isThai ? 'ตรวจสอบ Lot และประวัติการตัดขาย (FIFO)' : 'Inspect Lots & FIFO history',
                      ),
                      onTap: () {
                        Navigator.pop(sheetCtx);
                        LotInspectionScreen.show(context, trade.asset!);
                      },
                    ),
                  ListTile(
                    visualDensity: VisualDensity.compact,
                    leading: const Icon(Icons.delete_outline, color: Colors.red),
                    title: Text(
                      l10n?.invTradeDeleteAction ?? (isThai ? 'ลบรายการนี้' : 'Delete Trade'),
                      style: const TextStyle(color: Colors.red, fontWeight: FontWeight.w600),
                    ),
                    onTap: () {
                      Navigator.pop(sheetCtx);
                      _confirmDeleteTrade(trade);
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // ------------------------------------------------------------------
  // TAB 4: DIVIDENDS & INTEREST (Modern Boardless UX/UI)
  // ------------------------------------------------------------------

  String _dividendTypeLabel(String incomeType, AppLocalizations? l10n, bool isThai) {
    switch (incomeType) {
      case 'dividend':
        return l10n?.invDividendTypeDividend ?? (isThai ? 'ปันผล' : 'Dividend');
      case 'interest':
        return l10n?.invDividendTypeInterest ?? (isThai ? 'ดอกเบี้ย' : 'Interest');
      case 'bond_coupon':
        return l10n?.invDividendTypeCoupon ?? (isThai ? 'คูปอง' : 'Coupon');
      default:
        return l10n?.invDividendTypeOther ?? (isThai ? 'อื่นๆ' : 'Other');
    }
  }

  Widget _buildDividendsTab(
    BuildContext context,
    List<InvestmentIncomeRecord> allIncomes,
    bool isThai,
  ) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final isDark = theme.brightness == Brightness.dark;

    if (allIncomes.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.payments_outlined, size: 60, color: theme.colorScheme.onSurfaceVariant),
              const SizedBox(height: 12),
              Text(
                l10n?.invDividendEmpty ??
                    (isThai ? 'ยังไม่มีประวัติเงินปันผลหรือดอกเบี้ย' : 'No dividend or interest records yet'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15, color: theme.colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                icon: const Icon(Icons.add),
                label: Text(
                  l10n?.invDividendRecordAction ??
                      (isThai ? 'บันทึกปันผล / ดอกเบี้ย' : 'Record Dividend / Interest'),
                ),
                onPressed: () async {
                  final ok = await DividendIncomeDialog.show(context);
                  if (ok == true && mounted) {
                    ref.read(transactionsVersionProvider.notifier).state++;
                    _refreshData();
                  }
                },
              ),
            ],
          ),
        ),
      );
    }

    final availableYears = allIncomes
        .map((r) => r.incomeDate.toLocal().year)
        .toSet()
        .toList()
      ..sort((a, b) => b.compareTo(a));

    final int? effectiveYear = (_selectedDividendYear != null &&
            availableYears.contains(_selectedDividendYear))
        ? _selectedDividendYear
        : null;

    final query = _dividendSearchController.text.trim().toLowerCase();
    final filtered = allIncomes.where((r) {
      if (effectiveYear != null && r.incomeDate.toLocal().year != effectiveYear) {
        return false;
      }
      if (query.isNotEmpty) {
        final sym = (r.asset?.symbol ?? '').toLowerCase();
        final name = (r.asset?.name ?? '').toLowerCase();
        final acc = (r.accountName ?? '').toLowerCase();
        final note = (r.note ?? '').toLowerCase();
        if (!sym.contains(query) && !name.contains(query) && !acc.contains(query) && !note.contains(query)) {
          return false;
        }
      }
      return true;
    }).toList();

    final sumNetSatang = filtered.fold<int>(0, (s, r) => s + r.netAmountThbSatang);
    final sumGrossSatang = filtered.fold<int>(0, (s, r) => s + r.grossAmountThbSatang);
    final sumWhtSatang = filtered.fold<int>(0, (s, r) => s + r.withholdingTaxThbSatang);
    final hairlineColor = theme.colorScheme.outlineVariant.withValues(alpha: isDark ? 0.45 : 0.65);

    return RefreshIndicator(
      onRefresh: () async => _refreshData(),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: Column(
            children: [
              // 1. Compact Boardless Hero Summary
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                child: _buildDividendHeroCard(
                  context,
                  isThai: isThai,
                  l10n: l10n,
                  effectiveYear: effectiveYear,
                  netSatang: sumNetSatang,
                  grossSatang: sumGrossSatang,
                  whtSatang: sumWhtSatang,
                  count: filtered.length,
                ),
              ),

              // 2. Year Filter Pills (when > 1 year exists)
              if (availableYears.length > 1)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _buildCompactPill(
                            context,
                            label: l10n?.invRealizedAllYears ?? (isThai ? 'ทุกปี' : 'All Years'),
                            isSelected: effectiveYear == null,
                            activeColor: theme.colorScheme.primary,
                            onTap: () => setState(() => _selectedDividendYear = null),
                          ),
                          const SizedBox(width: 6),
                          ...availableYears.map((y) {
                            return Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: _buildCompactPill(
                                context,
                                label: '$y',
                                isSelected: effectiveYear == y,
                                activeColor: theme.colorScheme.primary,
                                onTap: () => setState(() => _selectedDividendYear = y),
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                  ),
                ),

              // 3. Mode Switch (By Date vs By Asset) + Search + Add
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 10, 4),
                child: Row(
                  children: [
                    Flexible(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: isDark ? 0.45 : 0.65),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _buildSegmentedModeOption(
                                  context,
                                  label: l10n?.invTradeGroupByTime ?? (isThai ? 'ตามเวลา' : 'By Date'),
                                  icon: Icons.schedule_rounded,
                                  isSelected: !_groupDividendsByAsset,
                                  onTap: () => setState(() => _groupDividendsByAsset = false),
                                ),
                                const SizedBox(width: 2),
                                _buildSegmentedModeOption(
                                  context,
                                  label: l10n?.invTradeGroupByAsset ?? (isThai ? 'ตามสินทรัพย์' : 'By Asset'),
                                  icon: Icons.layers_outlined,
                                  isSelected: _groupDividendsByAsset,
                                  onTap: () => setState(() => _groupDividendsByAsset = true),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        _isDividendSearchExpanded ? Icons.close : Icons.search_rounded,
                        size: 21,
                        color: (_isDividendSearchExpanded || _dividendSearchController.text.isNotEmpty)
                            ? theme.colorScheme.primary
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                      tooltip: isThai ? 'ค้นหา' : 'Search',
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        setState(() {
                          _isDividendSearchExpanded = !_isDividendSearchExpanded;
                          if (!_isDividendSearchExpanded && _dividendSearchController.text.isNotEmpty) {
                            _dividendSearchController.clear();
                          }
                        });
                      },
                    ),
                    IconButton(
                      key: const Key('dividend_tab_add_btn'),
                      icon: Icon(Icons.add_circle_outline_rounded, size: 22, color: theme.colorScheme.primary),
                      tooltip: l10n?.invDividendRecordAction ?? (isThai ? 'บันทึกปันผล / ดอกเบี้ย' : 'Record Dividend / Interest'),
                      visualDensity: VisualDensity.compact,
                      onPressed: () async {
                        final ok = await DividendIncomeDialog.show(context);
                        if (ok == true && mounted) {
                          ref.read(transactionsVersionProvider.notifier).state++;
                          _refreshData();
                        }
                      },
                    ),
                  ],
                ),
              ),

              // 4. Expandable Search Bar
              AnimatedSize(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeInOut,
                child: (_isDividendSearchExpanded || _dividendSearchController.text.isNotEmpty)
                    ? Padding(
                        padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
                        child: TextField(
                          controller: _dividendSearchController,
                          autofocus: false,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            hintText: l10n?.invDividendSearchHint ??
                                (isThai ? 'ค้นหาชื่อหุ้น บัญชี หรือบันทึก...' : 'Search symbol, account, or note...'),
                            prefixIcon: const Icon(Icons.search, size: 20),
                            suffixIcon: _dividendSearchController.text.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.clear, size: 18),
                                    onPressed: () => setState(() => _dividendSearchController.clear()),
                                  )
                                : null,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),

              // 5. Boardless Dividend List
              Expanded(
                child: filtered.isEmpty
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          SizedBox(
                            height: 220,
                            child: Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.search_off_rounded, size: 48, color: theme.colorScheme.onSurfaceVariant),
                                  const SizedBox(height: 10),
                                  Text(
                                    l10n?.invDividendNoMatch ??
                                        (isThai ? 'ไม่พบรายการปันผลที่ตรงกับคำค้นหา' : 'No matching dividend records'),
                                    style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      )
                    : _groupDividendsByAsset
                        ? _buildDividendsGroupedByAssetList(
                            context,
                            filtered,
                            isThai: isThai,
                            l10n: l10n,
                            hairlineColor: hairlineColor,
                          )
                        : _buildDividendsGroupedByMonthList(
                            context,
                            filtered,
                            isThai: isThai,
                            l10n: l10n,
                            hairlineColor: hairlineColor,
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDividendHeroCard(
    BuildContext context, {
    required bool isThai,
    required AppLocalizations? l10n,
    required int? effectiveYear,
    required int netSatang,
    required int grossSatang,
    required int whtSatang,
    required int count,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final positive = AppTheme.incomeColor(context);
    final whtColor = isDark ? const Color(0xFFFBBF24) : Colors.orange.shade800;
    final heroBg = isDark ? const Color(0xFF1A2332) : const Color(0xFFF0FDF4);
    final heroBorder = isDark ? const Color(0x2E34D399) : const Color(0xFFBBF7D0);

    final titleText = effectiveYear == null
        ? (l10n?.invDividendHeroTitle ?? (isThai ? 'ปันผล/ดอกเบี้ยสุทธิรวม' : 'Total Net Dividends'))
        : (l10n?.invDividendHeroYearTitle(effectiveYear) ??
            (isThai ? 'ปันผล/ดอกเบี้ย ปี ค.ศ. $effectiveYear' : 'Dividends · $effectiveYear'));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: heroBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: heroBorder, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  titleText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    '+${Money(netSatang).format(symbol: '฿')}',
                    style: VaultTheme.tabular(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: positive,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Divider(
            height: 1,
            thickness: 0.7,
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _CompactSummaryMetric(
                  label: l10n?.invDividendGrossLabel ?? (isThai ? 'ก่อนหักภาษี' : 'Gross'),
                  value: Money(grossSatang).format(symbol: '฿'),
                  labelColor: theme.colorScheme.onSurfaceVariant,
                  valueColor: theme.colorScheme.onSurface,
                ),
              ),
              Container(
                width: 1,
                height: 24,
                margin: const EdgeInsets.symmetric(horizontal: 8),
                color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
              ),
              Expanded(
                child: _CompactSummaryMetric(
                  label: l10n?.invDividendWhtLabel ?? (isThai ? 'หัก ณ ที่จ่าย' : 'WHT'),
                  value: Money(whtSatang).format(symbol: '฿'),
                  labelColor: theme.colorScheme.onSurfaceVariant,
                  valueColor: whtSatang > 0 ? whtColor : theme.colorScheme.onSurface,
                ),
              ),
              Container(
                width: 1,
                height: 24,
                margin: const EdgeInsets.symmetric(horizontal: 8),
                color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4),
              ),
              Expanded(
                child: _CompactSummaryMetric(
                  label: l10n?.invDividendCountLabel ?? (isThai ? 'จำนวนรายการ' : 'Records'),
                  value: l10n?.invDividendItemsCount(count) ?? (isThai ? '$count รายการ' : '$count records'),
                  labelColor: theme.colorScheme.onSurfaceVariant,
                  valueColor: theme.colorScheme.onSurface,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDividendsGroupedByMonthList(
    BuildContext context,
    List<InvestmentIncomeRecord> incomes, {
    required bool isThai,
    required AppLocalizations? l10n,
    required Color hairlineColor,
  }) {
    final theme = Theme.of(context);
    final grouped = <DateTime, List<InvestmentIncomeRecord>>{};
    for (final r in incomes) {
      final local = r.incomeDate.toLocal();
      final key = DateTime(local.year, local.month);
      grouped.putIfAbsent(key, () => []).add(r);
    }
    for (final list in grouped.values) {
      list.sort((a, b) => b.incomeDate.compareTo(a.incomeDate));
    }
    final sortedMonths = grouped.keys.toList()..sort((a, b) => b.compareTo(a));
    final monthFmt = DateFormat('MMMM yyyy', isThai ? 'th_TH' : 'en_US');

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
      itemCount: sortedMonths.length,
      itemBuilder: (context, mIdx) {
        final monthKey = sortedMonths[mIdx];
        final monthItems = grouped[monthKey]!;
        final netSumSatang = monthItems.fold<int>(0, (s, r) => s + r.netAmountThbSatang);
        final countLabel = l10n?.invDividendItemsCount(monthItems.length) ??
            (isThai ? '${monthItems.length} รายการ' : '${monthItems.length} records');

        return Padding(
          padding: EdgeInsets.only(bottom: mIdx == sortedMonths.length - 1 ? 0 : 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(2, 6, 2, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${monthFmt.format(monthKey)} · $countLabel',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '+${Money(netSumSatang).format(symbol: '฿')}',
                      style: VaultTheme.tabular(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.incomeColor(context),
                      ),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, thickness: 0.7, color: hairlineColor),
              ...monthItems.asMap().entries.map((entry) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildCompactDividendRow(
                      context,
                      entry.value,
                      isThai: isThai,
                      l10n: l10n,
                      showAssetIdentity: true,
                    ),
                    if (entry.key < monthItems.length - 1)
                      Divider(height: 1, indent: 48, thickness: 0.6, color: hairlineColor),
                  ],
                );
              }),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDividendsGroupedByAssetList(
    BuildContext context,
    List<InvestmentIncomeRecord> incomes, {
    required bool isThai,
    required AppLocalizations? l10n,
    required Color hairlineColor,
  }) {
    final theme = Theme.of(context);
    final grouped = <String, List<InvestmentIncomeRecord>>{};
    for (final r in incomes) {
      grouped.putIfAbsent(r.assetId, () => []).add(r);
    }

    final entries = grouped.entries.map((e) {
      final list = List<InvestmentIncomeRecord>.from(e.value)
        ..sort((a, b) => b.incomeDate.compareTo(a.incomeDate));
      final netSum = list.fold<int>(0, (s, r) => s + r.netAmountThbSatang);
      return (key: e.key, list: list, netSum: netSum);
    }).toList()
      ..sort((a, b) => b.netSum.compareTo(a.netSum));

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
      itemCount: entries.length,
      itemBuilder: (context, gIdx) {
        final group = entries[gIdx];
        final asset = group.list.first.asset;
        final symbol = asset?.symbol ?? 'ASSET';
        final whtSum = group.list.fold<int>(0, (s, r) => s + r.withholdingTaxThbSatang);
        final countLabel = l10n?.invDividendItemsCount(group.list.length) ??
            (isThai ? '${group.list.length} รายการ' : '${group.list.length} records');

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Theme(
              data: theme.copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                initiallyExpanded: gIdx == 0,
                tilePadding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                childrenPadding: EdgeInsets.zero,
                dense: true,
                leading: _buildCompactAssetIcon(theme, asset?.icon, symbol),
                title: Row(
                  children: [
                    Flexible(
                      child: Text(
                        symbol,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14.5,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                    if (asset?.currencyCode != null && asset!.currencyCode != 'THB') ...[
                      const SizedBox(width: 6),
                      _buildMicroBadge(
                        context,
                        label: asset.currencyCode,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ],
                ),
                subtitle: Text(
                  whtSum > 0
                      ? '$countLabel · ${l10n?.invDividendWhtLabel ?? (isThai ? 'หัก ณ ที่จ่าย' : 'WHT')} ${Money(whtSum).format(symbol: '฿')}'
                      : countLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: theme.colorScheme.onSurfaceVariant),
                ),
                trailing: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 130),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      '+${Money(group.netSum).format(symbol: '฿')}',
                      style: VaultTheme.tabular(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        color: AppTheme.incomeColor(context),
                      ),
                    ),
                  ),
                ),
                children: group.list.asMap().entries.map((entry) {
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(left: 10),
                        child: _buildCompactDividendRow(
                          context,
                          entry.value,
                          isThai: isThai,
                          l10n: l10n,
                          showAssetIdentity: false,
                        ),
                      ),
                      if (entry.key < group.list.length - 1)
                        Divider(height: 1, indent: 52, thickness: 0.6, color: hairlineColor),
                    ],
                  );
                }).toList(),
              ),
            ),
            if (gIdx < entries.length - 1)
              Divider(height: 1, thickness: 0.7, color: hairlineColor),
          ],
        );
      },
    );
  }

  Widget _buildCompactDividendRow(
    BuildContext context,
    InvestmentIncomeRecord record, {
    required bool isThai,
    required AppLocalizations? l10n,
    required bool showAssetIdentity,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final symbol = record.asset?.symbol ?? 'ASSET';
    final positive = AppTheme.incomeColor(context);
    final whtColor = isDark ? const Color(0xFFFBBF24) : Colors.orange.shade800;
    final typeLabel = _dividendTypeLabel(record.incomeType, l10n, isThai);

    final shortDate = showAssetIdentity
        ? DateFormat('d MMM yyyy', isThai ? 'th_TH' : 'en_US').format(record.incomeDate.toLocal())
        : DateFormat('d MMM yyyy', isThai ? 'th_TH' : 'en_US').format(record.incomeDate.toLocal());

    final subtitleParts = <String>[
      if (showAssetIdentity) shortDate,
      if (record.accountName != null && record.accountName!.trim().isNotEmpty) record.accountName!,
      if (record.note != null && record.note!.trim().isNotEmpty) record.note!.trim(),
    ];

    final microBadges = <Widget>[];
    if (record.withholdingTaxThbSatang > 0) {
      microBadges.add(
        _buildMicroBadge(
          context,
          label: '${l10n?.invDividendWhtLabel ?? (isThai ? 'หัก ณ ที่จ่าย' : 'WHT')} ${Money(record.withholdingTaxThbSatang).format(symbol: '฿')}',
          color: whtColor,
          strongBg: true,
        ),
      );
    }
    if (record.currencyCode != 'THB') {
      microBadges.add(
        _buildMicroBadge(
          context,
          label: '${isThai ? 'เรต' : 'Rate'} ${record.fxRate}',
          color: theme.colorScheme.onSurfaceVariant,
        ),
      );
    }
    if (record.isForeignIncome) {
      microBadges.add(
        _buildMicroBadge(
          context,
          label: l10n?.invDividendForeignBadge ?? (isThai ? 'ต่างประเทศ' : 'Foreign'),
          color: theme.colorScheme.primary,
        ),
      );
    }

    final leadingWidget = showAssetIdentity
        ? _buildCompactAssetIcon(theme, record.asset?.icon, symbol)
        : Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: positive.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.payments_outlined, size: 16, color: positive),
          );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: Key('dividend_row_${record.id}'),
        borderRadius: BorderRadius.circular(10),
        onTap: () => _showDividendActionSheet(context, record, isThai),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              leadingWidget,
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            showAssetIdentity ? symbol : shortDate,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: showAssetIdentity ? 14 : 13,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        _buildMicroBadge(
                          context,
                          label: typeLabel,
                          color: positive,
                          strongBg: true,
                        ),
                        if (showAssetIdentity && record.currencyCode != 'THB') ...[
                          const SizedBox(width: 4),
                          _buildMicroBadge(
                            context,
                            label: record.currencyCode,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ],
                      ],
                    ),
                    if (subtitleParts.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitleParts.join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    if (microBadges.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: microBadges,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 120),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        '+${Money(record.netAmountThbSatang).format(symbol: '฿')}',
                        style: VaultTheme.tabular(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                          color: positive,
                        ),
                      ),
                    ),
                    if (record.withholdingTaxThbSatang > 0)
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          '${l10n?.invDividendGrossLabel ?? (isThai ? 'ก่อนหัก' : 'Gross')} ${Money(record.grossAmountThbSatang).format(symbol: '฿')}',
                          style: VaultTheme.tabular(
                            fontSize: 10.5,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showDividendActionSheet(
    BuildContext context,
    InvestmentIncomeRecord record,
    bool isThai,
  ) async {
    final l10n = AppLocalizations.of(context);
    final symbol = record.asset?.symbol ?? 'ASSET';
    final fullDate = DateFormat('d MMM yyyy', isThai ? 'th_TH' : 'en_US').format(record.incomeDate.toLocal());
    final currSym = record.currencyCode == 'THB' ? '฿' : (record.currencyCode == 'USD' ? '\$' : '${record.currencyCode} ');
    final typeLabel = _dividendTypeLabel(record.incomeType, l10n, isThai);

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (sheetCtx) {
        final sheetTheme = Theme.of(sheetCtx);
        final isDark = sheetTheme.brightness == Brightness.dark;
        final maxSheetHeight = MediaQuery.sizeOf(sheetCtx).height * 0.78;
        final positive = AppTheme.incomeColor(sheetCtx);
        final whtColor = isDark ? const Color(0xFFFBBF24) : Colors.orange.shade800;

        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxSheetHeight),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _buildCompactAssetIcon(sheetTheme, record.asset?.icon, symbol),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    symbol,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                _buildMicroBadge(
                                  sheetCtx,
                                  label: typeLabel,
                                  color: positive,
                                  strongBg: true,
                                ),
                              ],
                            ),
                            Text(
                              fullDate,
                              style: TextStyle(fontSize: 12, color: sheetTheme.colorScheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        '+${Money(record.netAmountThbSatang).format(symbol: '฿')}',
                        style: VaultTheme.tabular(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                          color: positive,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: sheetTheme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: [
                        _buildKeyValueRow(
                          sheetCtx,
                          l10n?.invDividendGrossLabel ?? (isThai ? 'ก่อนหักภาษี' : 'Gross'),
                          record.currencyCode == 'THB'
                              ? Money(record.grossAmountThbSatang).format(symbol: '฿')
                              : '${Money(record.grossAmountOriginalSatang).format(symbol: currSym)} (${Money(record.grossAmountThbSatang).format(symbol: '฿')})',
                        ),
                        _buildKeyValueRow(
                          sheetCtx,
                          l10n?.invDividendWhtLabel ?? (isThai ? 'หัก ณ ที่จ่าย' : 'WHT'),
                          record.withholdingTaxThbSatang > 0
                              ? '-${Money(record.withholdingTaxThbSatang).format(symbol: '฿')}'
                              : Money(0).format(symbol: '฿'),
                          valueColor: record.withholdingTaxThbSatang > 0 ? whtColor : null,
                        ),
                        _buildKeyValueRow(
                          sheetCtx,
                          l10n?.whtNetCreditedLabel ?? (isThai ? 'ยอดสุทธิเข้าบัญชีจริง' : 'Net Received'),
                          Money(record.netAmountThbSatang).format(symbol: '฿'),
                          valueColor: positive,
                        ),
                        if (record.currencyCode != 'THB')
                          _buildKeyValueRow(sheetCtx, isThai ? 'อัตราแลกเปลี่ยน' : 'FX Rate', '${record.fxRate}'),
                        if (record.accountName != null && record.accountName!.isNotEmpty)
                          _buildKeyValueRow(sheetCtx, isThai ? 'บัญชีรับเงิน' : 'Account', record.accountName!),
                        _buildKeyValueRow(
                          sheetCtx,
                          l10n?.invTaxStatusLabel ?? (isThai ? 'ประเภทภาษีเงินได้' : 'Income Source'),
                          record.isForeignIncome
                              ? (l10n?.invDividendForeignBadge ?? (isThai ? 'ต่างประเทศ' : 'Foreign'))
                              : (l10n?.invDividendThaiBadge ?? (isThai ? 'ในประเทศ' : 'Domestic')),
                        ),
                        if (record.note != null && record.note!.trim().isNotEmpty)
                          _buildKeyValueRow(sheetCtx, isThai ? 'บันทึก' : 'Note', record.note!.trim()),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  ListTile(
                    visualDensity: VisualDensity.compact,
                    leading: Icon(Icons.edit_outlined, color: sheetTheme.colorScheme.primary),
                    title: Text(
                      l10n?.invDividendEditAction ?? (isThai ? 'แก้ไขรายการปันผล' : 'Edit Dividend Record'),
                    ),
                    onTap: () async {
                      Navigator.pop(sheetCtx);
                      final ok = await DividendIncomeDialog.show(context, incomeToEdit: record);
                      if (ok == true && mounted) {
                        ref.read(transactionsVersionProvider.notifier).state++;
                        _refreshData();
                      }
                    },
                  ),
                  ListTile(
                    visualDensity: VisualDensity.compact,
                    leading: const Icon(Icons.delete_outline, color: Colors.red),
                    title: Text(
                      l10n?.invDividendDeleteAction ?? (isThai ? 'ลบรายการปันผล' : 'Delete Record'),
                      style: const TextStyle(color: Colors.red, fontWeight: FontWeight.w600),
                    ),
                    onTap: () {
                      Navigator.pop(sheetCtx);
                      _confirmDeleteDividend(record);
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _confirmDeleteDividend(InvestmentIncomeRecord record) async {
    final l10n = AppLocalizations.of(context);
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final symbol = record.asset?.symbol ?? 'ASSET';

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          l10n?.invDividendDeleteTitle ?? (isThai ? 'ยืนยันลบรายการปันผล' : 'Delete Dividend Record?'),
        ),
        content: Text(
          l10n?.invDividendDeleteBody(symbol) ??
              (isThai
                  ? 'ต้องการลบรายการปันผล/ดอกเบี้ยของ $symbol ใช่หรือไม่? รายการในบัญชีเงินสดจะถูกลบไปด้วย'
                  : 'Delete this dividend/interest record for $symbol? The linked cash transaction will also be removed.'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(isThai ? 'ยกเลิก' : 'Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(isThai ? 'ลบรายการ' : 'Delete'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await ref.read(investmentsDaoProvider).softDeleteInvestmentIncome(record.id);
      if (mounted) {
        ref.read(transactionsVersionProvider.notifier).state++;
        _refreshData();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n?.invDividendDeleted ?? (isThai ? 'ลบรายการปันผลเรียบร้อยแล้ว' : 'Dividend record deleted')),
          ),
        );
      }
    }
  }
}

class _CompactSummaryMetric extends StatelessWidget {
  final String label;
  final String value;
  final Color labelColor;
  final Color valueColor;

  const _CompactSummaryMetric({
    required this.label,
    required this.value,
    required this.labelColor,
    required this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: labelColor,
            height: 1.25,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 2),
        Align(
          alignment: Alignment.centerLeft,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
                color: valueColor,
                height: 1.25,
              ),
              maxLines: 1,
            ),
          ),
        ),
      ],
    );
  }
}
