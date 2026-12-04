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
import 'asset_form_dialog.dart';
import 'buy_sell_trade_dialog.dart';
import 'dividend_income_dialog.dart';
import 'monthly_valuation_screen.dart';
import 'lot_inspection_screen.dart';
import 'price_sync_summary_sheet.dart';
import '../data/market_price_sync_controller.dart';
import '../../settings/presentation/trash_bin_screen.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../core/widgets/category_icon_helper.dart';

class PortfolioScreen extends ConsumerStatefulWidget {
  const PortfolioScreen({super.key});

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
  late Future<List<dynamic>> _dataFuture;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _reloadFuture();
  }

  void _reloadFuture() {
    final invDao = ref.read(investmentsDaoProvider);
    _dataFuture = Future.wait([
      invDao.getPortfolioSummary(),
      invDao.getAllPortfolios(),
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
                              leading: Icon(
                                Icons.folder_special_rounded,
                                color: isSelected ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant,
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
                                    child: const Icon(Icons.folder_special_rounded, color: Colors.indigo),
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
    final isEdit = portfolioToEdit != null;

    final result = await showDialog<bool>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        title: Text(isEdit ? (isThai ? 'แก้ไขพอร์ต' : 'Edit Portfolio') : (isThai ? 'สร้างพอร์ตลงทุนใหม่' : 'Create New Portfolio')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              autofocus: true,
              decoration: InputDecoration(
                labelText: isThai ? 'ชื่อพอร์ต (เช่น DCA เกษียณ, หุ้นปันผล)' : 'Portfolio Name',
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: descCtrl,
              decoration: InputDecoration(
                labelText: isThai ? 'คำอธิบาย (ไม่บังคับ)' : 'Description (Optional)',
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dlgCtx, false), child: Text(isThai ? 'ยกเลิก' : 'Cancel')),
          FilledButton(
            onPressed: () {
              if (nameCtrl.text.trim().isNotEmpty) {
                Navigator.pop(dlgCtx, true);
              }
            },
            child: Text(isThai ? 'บันทึก' : 'Save'),
          ),
        ],
      ),
    );

    if (result == true) {
      if (isEdit) {
        await invDao.updatePortfolio(
          id: portfolioToEdit.id,
          name: nameCtrl.text.trim(),
          description: descCtrl.text.trim().isEmpty ? null : descCtrl.text.trim(),
        );
      } else {
        await invDao.createPortfolio(
          name: nameCtrl.text.trim(),
          description: descCtrl.text.trim().isEmpty ? null : descCtrl.text.trim(),
        );
      }
      if (mounted) setState(() {});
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
    final l10n = AppLocalizations.of(context);
    final isThai = Localizations.localeOf(context).languageCode == 'th';

    return Scaffold(
      appBar: AppBar(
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
              PopupMenuItem(value: 'trash', child: Row(children: [const Icon(Icons.delete_outline), const SizedBox(width: 8), Text(isThai ? 'ถังขยะหุ้น (กู้คืนหุ้นที่ลบ)' : 'Trash Bin (Restore Assets)')])),
            ],
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.center,
          tabs: [
            Tab(text: l10n?.holdings ?? (isThai ? 'สินทรัพย์ที่ถือครอง' : 'Holdings'), icon: const Icon(Icons.pie_chart)),
            Tab(text: l10n?.realizedPnl ?? (isThai ? 'กำไรที่รับรู้แล้ว' : 'Realized P&L'), icon: const Icon(Icons.history)),
            Tab(text: l10n?.history ?? (isThai ? 'ประวัติการซื้อ-ขาย' : 'Trade History'), icon: const Icon(Icons.swap_horiz)),
          ],
        ),
      ),
      body: FutureBuilder<List<dynamic>>(
        future: _dataFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final summary = snapshot.data?[0] as PortfolioSummary?;
          final portfolios = (snapshot.data?[1] as List<InvestmentPortfolio>?) ?? [];
          final holdings = summary?.holdings ?? [];

          return TabBarView(
            controller: _tabController,
            children: [
              // Tab 1: Holdings & Portfolio Overview
              _buildHoldingsTab(context, summary, holdings, portfolios, isThai),

              // Tab 2: Realized Gain/Loss Summary
              _buildRealizedGainLossTab(context, invDao, isThai),

              // Tab 3: Trade History
              _buildTradeHistoryTab(context, invDao, isThai),
            ],
          );
        },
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

    // Selected portfolio name label
    String? currentPortfolioName;
    if (_isPortfolioFilterMode && _selectedPortfolioFilter != null) {
      if (_selectedPortfolioFilter == '__unassigned__') {
        currentPortfolioName = isThai ? 'ทั่วไป (ไม่มีพอร์ต)' : 'Unassigned';
      } else {
        currentPortfolioName = portfolios.firstWhere(
          (p) => p.id == _selectedPortfolioFilter,
          orElse: () => InvestmentPortfolio(id: '', name: isThai ? 'ไม่พบพอร์ต' : 'Unknown', isDefault: false, createdAt: DateTime.now(), updatedAt: DateTime.now(), syncVersion: 1),
        ).name;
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
              // Segmented Icon Switch: Toggle Categories vs Portfolios (Icon Only)
              Container(
                height: 40,
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6)),
                ),
                padding: const EdgeInsets.all(3),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Tooltip(
                      message: isThai ? 'โหมดหมวดหมู่สินทรัพย์' : 'Categories Mode',
                      child: InkWell(
                        borderRadius: BorderRadius.circular(9),
                        onTap: () {
                          if (_isPortfolioFilterMode) {
                            setState(() {
                              _isPortfolioFilterMode = false;
                              _selectedCategoryFilter = 'all';
                              _selectedPortfolioFilter = null;
                            });
                          }
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          curve: Curves.easeOutCubic,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                          decoration: BoxDecoration(
                            color: !_isPortfolioFilterMode
                                ? theme.colorScheme.surface
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(9),
                            boxShadow: !_isPortfolioFilterMode
                                ? [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.08),
                                      blurRadius: 4,
                                      offset: const Offset(0, 1),
                                    ),
                                  ]
                                : null,
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            Icons.category_outlined,
                            size: 19,
                            color: !_isPortfolioFilterMode
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 2),
                    Tooltip(
                      message: isThai ? 'โหมดพอร์ตการลงทุน' : 'Portfolios Mode',
                      child: InkWell(
                        borderRadius: BorderRadius.circular(9),
                        onTap: () {
                          if (!_isPortfolioFilterMode) {
                            setState(() {
                              _isPortfolioFilterMode = true;
                              _selectedCategoryFilter = 'all';
                              _selectedPortfolioFilter = null;
                            });
                          }
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          curve: Curves.easeOutCubic,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                          decoration: BoxDecoration(
                            color: _isPortfolioFilterMode
                                ? theme.colorScheme.surface
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(9),
                            boxShadow: _isPortfolioFilterMode
                                ? [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.08),
                                      blurRadius: 4,
                                      offset: const Offset(0, 1),
                                    ),
                                  ]
                                : null,
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            Icons.folder_special_rounded,
                            size: 19,
                            color: _isPortfolioFilterMode
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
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
                              avatar: const Icon(Icons.folder_special_rounded, size: 15),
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

            String? assetPortfolioName;
            if (h.asset.portfolioId != null) {
              assetPortfolioName = portfolios.where((p) => p.id == h.asset.portfolioId).firstOrNull?.name;
            }
            final metadataText = ' · ${h.asset.currencyCode}${assetPortfolioName != null ? ' · $assetPortfolioName' : ''}';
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
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                      child: Row(
                        children: [
                          _buildCompactAssetIcon(theme, h.asset.icon, h.asset.symbol),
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
                                        h.asset.symbol,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 14.5,
                                          color: theme.colorScheme.onSurface,
                                        ),
                                      ),
                                    ),
                                    Flexible(
                                      child: Text(
                                        metadataText,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: theme.colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                if (hasPrev)
                                  Text.rich(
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
                                    overflow: TextOverflow.ellipsis,
                                  )
                                else
                                  Text(
                                    '${_formatUnitPrice(currentUnit, h.asset.currencyCode)} ${isThai ? '/ หน่วย' : '/ unit'}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: theme.colorScheme.onSurfaceVariant,
                                      fontFeatures: const [FontFeature.tabularFigures()],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                valMoney.format(symbol: '฿'),
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14.5,
                                  color: theme.colorScheme.onSurface,
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${isProfit ? '+' : ''}${pnlMoney.format(symbol: '฿')} (${isProfit ? '+' : ''}${itemPct.toStringAsFixed(1)}%)',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 11.5,
                                  color: pnlColor,
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(width: 2),
                          PopupMenuButton<String>(
                            tooltip: l10n?.portfolioRowMoreTooltip ?? (isThai ? 'ตัวเลือกสินทรัพย์' : 'Asset options'),
                            icon: Icon(Icons.more_vert, size: 19, color: theme.colorScheme.onSurfaceVariant),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 32, minHeight: 40),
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
                                    Text(l10n?.portfolioAssignToPortfolio ?? (isThai ? 'จัดเข้าพอร์ตการลงทุน' : 'Assign to Portfolio')),
                                  ],
                                ),
                              ),
                              PopupMenuItem(
                                value: 'edit',
                                child: Row(
                                  children: [
                                    const Icon(Icons.edit_outlined, size: 18, color: Colors.orange),
                                    const SizedBox(width: 8),
                                    Text(l10n?.portfolioEditAssetInfo ?? (isThai ? 'แก้ไขข้อมูลสินทรัพย์' : 'Edit Asset Info')),
                                  ],
                                ),
                              ),
                              PopupMenuItem(
                                value: 'buy',
                                child: Row(
                                  children: [
                                    const Icon(Icons.add_shopping_cart, size: 18, color: Colors.blue),
                                    const SizedBox(width: 8),
                                    Text(isThai ? 'ซื้อเพิ่ม (Buy)' : 'Buy more (Buy)'),
                                  ],
                                ),
                              ),
                              PopupMenuItem(
                                value: 'sell',
                                child: Row(
                                  children: [
                                    const Icon(Icons.sell, size: 18, color: Colors.green),
                                    const SizedBox(width: 8),
                                    Text(isThai ? 'ขาย (Sell FIFO)' : 'Sell (Sell FIFO)'),
                                  ],
                                ),
                              ),
                              PopupMenuItem(
                                value: 'lots',
                                child: Row(
                                  children: [
                                    const Icon(Icons.receipt_long, size: 18, color: Colors.purple),
                                    const SizedBox(width: 8),
                                    Text(isThai ? 'ตรวจสอบ Lot (FIFO)' : 'Inspect Lots (FIFO)'),
                                  ],
                                ),
                              ),
                            ],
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
              final assetPortfolioName = asset.portfolioId != null
                  ? portfolios.where((p) => p.id == asset.portfolioId).firstOrNull?.name
                  : null;
              final metaParts = <String>[
                asset.currencyCode,
                if (asset.market != null && asset.market!.isNotEmpty) asset.market!,
                ?assetPortfolioName,
              ];
              final metaSuffix = ' · ${metaParts.join(' · ')}';

              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                    child: Row(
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
                                  Flexible(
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
                                  Flexible(
                                    child: Text(
                                      metaSuffix,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                asset.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.tonal(
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            minimumSize: const Size(0, 32),
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () async {
                            final ok = await BuySellTradeDialog.show(context, initialAsset: asset, initialIsBuy: true);
                            if (ok == true && mounted) _refreshData();
                          },
                          child: Text(isThai ? 'ซื้อ' : 'Buy', style: const TextStyle(fontSize: 12)),
                        ),
                        PopupMenuButton<String>(
                          tooltip: l10n?.portfolioRowMoreTooltip ?? (isThai ? 'ตัวเลือกสินทรัพย์' : 'Asset options'),
                          icon: const Icon(Icons.more_vert, size: 19),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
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
                                  Text(l10n?.portfolioAssignToPortfolio ?? (isThai ? 'จัดเข้าพอร์ตการลงทุน' : 'Assign to Portfolio')),
                                ],
                              ),
                            ),
                            PopupMenuItem(
                              value: 'edit',
                              child: Row(
                                children: [
                                  const Icon(Icons.edit_outlined, size: 18),
                                  const SizedBox(width: 8),
                                  Text(isThai ? 'แก้ไขข้อมูล' : 'Edit Asset'),
                                ],
                              ),
                            ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Row(
                                children: [
                                  const Icon(Icons.delete_outline, size: 18, color: Colors.red),
                                  const SizedBox(width: 8),
                                  Text(
                                    isThai ? 'ลบสินทรัพย์' : 'Delete Asset',
                                    style: const TextStyle(color: Colors.red),
                                  ),
                                ],
                              ),
                            ),
                          ],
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
                  isThai ? '+ เพิ่มสินทรัพย์ใหม่' : '+ Add New Asset',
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

  Widget _buildRealizedGainLossTab(BuildContext context, InvestmentsDao invDao, bool isThai) {
    return FutureBuilder<List<RealizedGainLossYearSummary>>(
      future: invDao.getRealizedGainLossByYear(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final summaries = snapshot.data ?? [];
        if (summaries.isEmpty) {
          return Center(
            child: Text(isThai ? 'ยังไม่มีประวัติกำไร/ขาดทุนที่รับรู้แล้ว (ยังไม่มีการขายสินทรัพย์)' : 'No realized gain/loss history yet (No sell transactions)'),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: summaries.length,
          itemBuilder: (context, index) {
            final y = summaries[index];
            final netMoney = Money(y.totalRealizedGainLossThbSatang);
            final priceMoney = Money(y.totalPriceGainLossThbSatang);
            final fxMoney = Money(y.totalFxGainLossThbSatang);
            final feeMoney = Money(y.totalFeeThbSatang);
            final costMoney = Money(y.totalCostThbSatang);
            final sellPriceMoney = Money(y.totalSellPriceThbSatang);
            final buyCostMoney = Money(y.totalBuyCostThbSatang);
            final isProfit = y.totalRealizedGainLossThbSatang >= 0;

            return Card(
              margin: const EdgeInsets.only(bottom: 16),
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? const Color(0x22FFFFFF)
                      : const Color(0xFFE2E8F0),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Year & Net P&L Header
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.calendar_today_rounded, size: 16, color: Theme.of(context).colorScheme.primary),
                            const SizedBox(width: 8),
                            Text(
                              isThai ? 'ปีภาษี ค.ศ. ${y.year} (พ.ศ. ${y.year + 543})' : 'Tax Year ${y.year}',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                            ),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: (isProfit ? AppTheme.incomeColor(context) : AppTheme.expenseColor(context)).withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            isProfit ? '+${netMoney.format(symbol: '฿')}' : netMoney.format(symbol: '฿'),
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                              color: isProfit ? AppTheme.incomeColor(context) : AppTheme.expenseColor(context),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Clean 3-Metric Summary Strip
                    Container(
                      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              children: [
                                Text(isThai ? 'ยอดขายรวม' : 'Total Sales', style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                                const SizedBox(height: 2),
                                Text(sellPriceMoney.format(symbol: '฿'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                              ],
                            ),
                          ),
                          Container(width: 1, height: 26, color: Theme.of(context).colorScheme.outlineVariant),
                          Expanded(
                            child: Column(
                              children: [
                                Text(isThai ? 'เงินต้นที่ขาย' : 'Cost Sold', style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                                const SizedBox(height: 2),
                                Text(costMoney.format(symbol: '฿'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                              ],
                            ),
                          ),
                          if (y.totalBuyCostThbSatang > 0) ...[
                            Container(width: 1, height: 26, color: Theme.of(context).colorScheme.outlineVariant),
                            Expanded(
                              child: Column(
                                children: [
                                  Text(isThai ? 'ซื้อเพิ่มปีนี้' : 'Bought This Year', style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                                  const SizedBox(height: 2),
                                  Text(buyCostMoney.format(symbol: '฿'), style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.secondary)),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),

                    // Subtle breakdown note
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Text(
                        isThai
                            ? 'กำไรจากราคา: ${priceMoney.format(symbol: '฿')}  •  จาก FX: ${fxMoney.format(symbol: '฿')}${y.totalFeeThbSatang > 0 ? '  •  ค่าธรรมเนียม: ${feeMoney.format(symbol: '฿')}' : ''}'
                            : 'Price P&L: ${priceMoney.format(symbol: '฿')}  •  FX: ${fxMoney.format(symbol: '฿')}${y.totalFeeThbSatang > 0 ? '  •  Fee: ${feeMoney.format(symbol: '฿')}' : ''}',
                        style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant),
                      ),
                    ),

                    // รายละเอียดหุ้นที่มีการซื้อขายในปีภาษีนี้ (Clean Expandable List)
                    if (y.assetSummaries.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      const Divider(height: 1),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Icon(Icons.pie_chart_outline_rounded, size: 14, color: Theme.of(context).colorScheme.primary),
                          const SizedBox(width: 6),
                          Text(
                            isThai ? 'รายละเอียดหุ้นที่มีการซื้อขาย (${y.assetSummaries.length})' : 'Traded Assets Details (${y.assetSummaries.length})',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ...y.assetSummaries.map((a) {
                        final aCostMoney = Money(a.totalCostThbSatang);
                        final aSellPriceMoney = Money(a.totalSellPriceThbSatang);
                        final aNetMoney = Money(a.realizedGainLossThbSatang);
                        final aPriceMoney = Money(a.priceGainLossThbSatang);
                        final aFxMoney = Money(a.fxGainLossThbSatang);
                        final aBuyCostMoney = Money(a.totalBuyCostThbSatang);
                        final isAssetProfit = a.realizedGainLossThbSatang >= 0;

                        String netQtyStr;
                        if (a.quantityBought > Decimal.zero && a.quantitySold > Decimal.zero) {
                          netQtyStr = isThai
                              ? 'ซื้อ ${a.quantityBought} | ขาย ${a.quantitySold}'
                              : 'Buy ${a.quantityBought} | Sell ${a.quantitySold}';
                        } else if (a.quantitySold > Decimal.zero) {
                          netQtyStr = isThai ? 'ขาย ${a.quantitySold} หน่วย' : 'Sell ${a.quantitySold} units';
                        } else {
                          netQtyStr = isThai ? 'ซื้อ ${a.quantityBought} หน่วย' : 'Buy ${a.quantityBought} units';
                        }

                        return Theme(
                          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 6),
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.25),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.5),
                              ),
                            ),
                            child: ExpansionTile(
                              tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
                              childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                              dense: true,
                              title: Row(
                                children: [
                                  Text(a.asset.symbol, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                                  const SizedBox(width: 6),
                                  Text(
                                    '($netQtyStr)',
                                    style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant),
                                  ),
                                ],
                              ),
                              trailing: a.quantitySold > Decimal.zero
                                  ? Text(
                                      '${isAssetProfit ? '+' : ''}${aNetMoney.format(symbol: '฿')}',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13,
                                        color: isAssetProfit ? AppTheme.incomeColor(context) : AppTheme.expenseColor(context),
                                      ),
                                    )
                                  : Text(
                                      isThai ? 'ซื้อเข้า' : 'Bought',
                                      style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant),
                                    ),
                              children: [
                                const Divider(height: 1),
                                const SizedBox(height: 8),
                                if (a.quantitySold > Decimal.zero) ...[
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(isThai ? 'ยอดขายรวม:' : 'Total Sales:', style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                                      Text(aSellPriceMoney.format(symbol: '฿'), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(isThai ? 'เงินต้นที่ขาย:' : 'Cost Sold:', style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                                      Text(aCostMoney.format(symbol: '฿'), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                          isThai
                                              ? 'กำไรราคา: ${aPriceMoney.format(symbol: '฿')} • FX: ${aFxMoney.format(symbol: '฿')}'
                                              : 'Price: ${aPriceMoney.format(symbol: '฿')} • FX: ${aFxMoney.format(symbol: '฿')}',
                                          style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                                      if (a.feeThbSatang > 0)
                                        Text(
                                            isThai
                                                ? 'ค่าธรรมเนียม: ${Money(a.feeThbSatang).format(symbol: '฿')}'
                                                : 'Fee: ${Money(a.feeThbSatang).format(symbol: '฿')}',
                                            style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                                    ],
                                  ),
                                ],
                                if (a.quantityBought > Decimal.zero) ...[
                                  const SizedBox(height: 3),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(isThai ? 'เงินต้นที่ซื้อในปีนี้:' : 'Bought This Year:', style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                                      Text(aBuyCostMoney.format(symbol: '฿'), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.secondary)),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      }),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildTradeHistoryTab(BuildContext context, InvestmentsDao invDao, bool isThai) {
    return FutureBuilder<List<InvestmentTradeRecord>>(
      future: invDao.getInvestmentTrades(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final trades = snapshot.data ?? [];
        if (trades.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.swap_horiz, size: 64, color: Colors.grey.shade400),
                const SizedBox(height: 12),
                Text(isThai ? 'ยังไม่มีประวัติการซื้อ-ขายสินทรัพย์' : 'No trade history yet', style: const TextStyle(fontSize: 16, color: Colors.grey)),
                const SizedBox(height: 16),
                FilledButton.icon(
                  icon: const Icon(Icons.add),
                  label: Text(isThai ? 'บันทึก ซื้อ / ขาย' : 'Record Trade'),
                  onPressed: () async {
                    final ok = await BuySellTradeDialog.show(context);
                    if (ok == true && mounted) setState(() {});
                  },
                ),
              ],
            ),
          );
        }

        final dateFormat = DateFormat('d MMM yyyy, HH:mm', isThai ? 'th_TH' : 'en_US');

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: trades.length,
          itemBuilder: (context, index) {
            final trade = trades[index];
            final isBuy = trade.tradeType == 'buy';
            final symbol = trade.asset?.symbol ?? 'ASSET';
            final totalMoney = Money(trade.totalThbSatang);
            final feeMoney = Money(trade.feeThbSatang);
            final hasRealizedPnl = !isBuy && trade.realizedGainLossThbSatang != null;
            final isRealizedProfit = (trade.realizedGainLossThbSatang ?? 0) >= 0;

            final buyBadgeColor = AppTheme.incomeColor(context);
            final sellBadgeColor = Theme.of(context).colorScheme.tertiary;

            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? const Color(0x22FFFFFF)
                      : const Color(0xFFE2E8F0),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Row 1: Type Badge, Symbol, and Net Amount (Single clear display)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: (isBuy ? buyBadgeColor : sellBadgeColor).withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                isBuy ? (isThai ? 'ซื้อ' : 'BUY') : (isThai ? 'ขาย' : 'SELL'),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: isBuy ? buyBadgeColor : sellBadgeColor,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(symbol, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                            if (trade.asset?.currencyCode != null && trade.asset!.currencyCode != 'THB') ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  trade.asset!.currencyCode,
                                  style: TextStyle(fontSize: 10, color: Theme.of(context).colorScheme.onSurfaceVariant),
                                ),
                              ),
                            ],
                          ],
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              isBuy ? '-${totalMoney.format(symbol: '฿')}' : '+${totalMoney.format(symbol: '฿')}',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                                color: isBuy
                                    ? Theme.of(context).colorScheme.primary
                                    : AppTheme.incomeColor(context),
                              ),
                            ),
                            const SizedBox(width: 4),
                            IconButton(
                              icon: const Icon(Icons.delete_outline, size: 18, color: Colors.red),
                              tooltip: isThai ? 'ลบรายการนี้' : 'Delete this trade',
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              onPressed: () => _confirmDeleteTrade(trade),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),

                    // Row 2: Date & Account
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          dateFormat.format(trade.tradeDate),
                          style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant),
                        ),
                        if (trade.accountName != null)
                          Text(
                            trade.accountName!,
                            style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const Divider(height: 1),
                    const SizedBox(height: 8),

                    // Row 3: Quantity & Price
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Builder(
                          builder: (context) {
                            final currSym = trade.currencyCode == 'THB' ? '฿' : '\$';
                            String priceText;
                            if (trade.pricePerUnitOriginal != null) {
                              priceText = '$currSym${trade.pricePerUnitOriginal}';
                            } else {
                              priceText = Money(trade.priceOriginalSatang).format(symbol: currSym);
                            }
                            return Text(
                              '${trade.quantity} ${isThai ? "หน่วย" : "units"} @ $priceText',
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                            );
                          },
                        ),
                        if (hasRealizedPnl)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: (isRealizedProfit ? AppTheme.incomeColor(context) : AppTheme.expenseColor(context)).withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              '${isRealizedProfit ? (isThai ? 'กำไร: +' : 'Profit: +') : (isThai ? 'ขาดทุน: ' : 'Loss: ')}${Money(trade.realizedGainLossThbSatang!).format(symbol: '฿')}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: isRealizedProfit ? AppTheme.incomeColor(context) : AppTheme.expenseColor(context),
                              ),
                            ),
                          ),
                      ],
                    ),

                    // Additional Details (FX Rate, Fee, FIFO Lot inspection)
                    if (trade.currencyCode != 'THB' || trade.feeThbSatang > 0 || trade.costThbSatang != null || trade.asset != null) ...[
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              if (trade.currencyCode != 'THB')
                                Text(
                                  '${isThai ? "เรต" : "Rate"}: ${trade.fxRate}',
                                  style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant),
                                ),
                              if (trade.currencyCode != 'THB' && trade.feeThbSatang > 0)
                                Text(
                                  '  •  ',
                                  style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant),
                                ),
                              if (trade.feeThbSatang > 0)
                                Text(
                                  '${isThai ? "ค่าธรรมเนียม" : "Fee"}: ${feeMoney.format(symbol: '฿')}',
                                  style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant),
                                ),
                            ],
                          ),
                          if (trade.asset != null)
                            InkWell(
                              onTap: () => LotInspectionScreen.show(context, trade.asset!),
                              borderRadius: BorderRadius.circular(4),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.receipt_long, size: 13, color: Theme.of(context).colorScheme.primary),
                                    const SizedBox(width: 3),
                                    Text(
                                      isThai ? 'Lot FIFO' : 'FIFO Lots',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: Theme.of(context).colorScheme.primary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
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
