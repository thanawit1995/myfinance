import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/database/daos/credit_card_dao.dart';
import '../../../../core/money/money.dart';
import '../../../../core/widgets/adaptive_form_modal.dart';
import '../../../../core/widgets/app_icon_selector.dart';
import '../../../../core/widgets/category_icon_helper.dart';
import '../../../../l10n/app_localizations.dart';
import 'account_detail_screen.dart';
import 'credit_card_summary_screen.dart';
import 'add_account_dialog.dart';
import 'edit_credit_card_dialog.dart';
import '../../../../core/theme/vault_theme.dart';
import '../../investments/presentation/portfolio_screen.dart';

class AccountsScreen extends ConsumerStatefulWidget {
  final bool showAppBar;

  const AccountsScreen({super.key, this.showAppBar = true});

  @override
  ConsumerState<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends ConsumerState<AccountsScreen> {
  ({List<Account> accounts, int totalCash, int portValue, int totalCreditCardDebt})? _cachedData;
  Map<String, ({int nativeBalanceSatang, int thbEquivalentSatang, Decimal fxRate})> _balanceBreakdowns = {};
  Map<String, CreditCardSummary?> _ccSummaries = {};
  Object? _loadError;
  int _loadGeneration = 0;

  @override
  void initState() {
    super.initState();
    _reloadData();
  }

  Future<void> _reloadData() async {
    final gen = ++_loadGeneration;
    try {
      final accDao = ref.read(accountsDaoProvider);
      final ccDao = ref.read(creditCardDaoProvider);
      final accounts = await accDao.getAllAccounts();
      final nonCardAccounts = accounts.where((a) => a.accountType != 'credit_card').toList();
      final cardAccounts = accounts.where((a) => a.accountType == 'credit_card').toList();

      final results = await Future.wait<dynamic>([
        ref.read(investmentsDaoProvider).getPortfolioSummary().then((s) => s.totalValueThbSatang).catchError((_) => 0),
        accDao.getTotalCashSatang(),
        Future.wait(nonCardAccounts.map((a) async => MapEntry(a.id, await accDao.getAccountBalanceBreakdown(a.id)))),
        Future.wait(cardAccounts.map((cc) async {
          try {
            return MapEntry<String, CreditCardSummary?>(cc.id, await ccDao.getSummary(cc.id));
          } catch (_) {
            return MapEntry<String, CreditCardSummary?>(cc.id, null);
          }
        })),
      ]);

      final portValue = results[0] as int;
      final totalCash = results[1] as int;
      final breakdownEntries =
          results[2] as List<MapEntry<String, ({int nativeBalanceSatang, int thbEquivalentSatang, Decimal fxRate})>>;
      final ccEntries = results[3] as List<MapEntry<String, CreditCardSummary?>>;

      final breakdownsMap = Map.fromEntries(breakdownEntries);
      final ccMap = Map.fromEntries(ccEntries);
      int totalCreditCardDebt = 0;
      for (final summary in ccMap.values) {
        totalCreditCardDebt += summary?.totalDebtSatang ?? 0;
      }

      if (!mounted || gen != _loadGeneration) return;
      setState(() {
        _cachedData = (
          accounts: accounts,
          totalCash: totalCash,
          portValue: portValue,
          totalCreditCardDebt: totalCreditCardDebt,
        );
        _balanceBreakdowns = breakdownsMap;
        _ccSummaries = ccMap;
        _loadError = null;
      });
    } catch (e) {
      if (!mounted || gen != _loadGeneration) return;
      if (_cachedData == null) {
        setState(() {
          _loadError = e;
        });
      }
    }
  }

  Future<void> _openAddAccountDialog() async {
    final added = await AddAccountDialog.show(context);
    if (added == true && mounted) {
      _reloadData();
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(transactionsVersionProvider, (prev, next) {
      if (prev != next && mounted) {
        _reloadData();
      }
    });
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final isDark = VaultTheme.isDark(context);
    final isLumi = VaultTheme.isLumi(context);
    final ext = VaultTheme.extension(context);

    return Scaffold(
      backgroundColor: VaultTheme.background(context),
      appBar: widget.showAppBar
          ? AppBar(
              title: Text(l10n?.accounts ?? (isThai ? 'บัญชีทั้งหมด' : 'All Accounts')),
              actions: [
                IconButton(
                  icon: const Icon(Icons.add),
                  tooltip: l10n?.accountsAddAccount ?? (isThai ? 'เพิ่มบัญชี' : 'Add Account'),
                  onPressed: _openAddAccountDialog,
                ),
              ],
            )
          : null,
      body: SafeArea(
        top: !widget.showAppBar,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: Builder(
              builder: (context) {
                if (_cachedData == null && _loadError == null) {
                  return const Center(child: CircularProgressIndicator());
                }

                if (_cachedData == null && _loadError != null) {
                  return Center(
                    child: Text(
                      '${isThai ? "เกิดข้อผิดพลาด" : "Error"}: $_loadError',
                      style: TextStyle(color: VaultTheme.negative(context)),
                    ),
                  );
                }

                final data = _cachedData!;
                final accounts = data.accounts;
                final totalCash = data.totalCash;
                final portValue = data.portValue;
                final totalCreditCardDebt = data.totalCreditCardDebt;

                // Group accounts
                final domesticThb = accounts.where((a) => a.isDomestic && a.accountType == 'bank').toList();
                final fcd = accounts.where((a) => a.isDomestic && a.accountType == 'fcd').toList();
                final offshore = accounts.where((a) => !a.isDomestic).toList();
                final creditCards = accounts.where((a) => a.accountType == 'credit_card').toList();

                final heroTitleColor = isLumi
                    ? (isDark ? const Color(0xFFFFB4D1) : const Color(0xFF8A3052))
                    : VaultTheme.secondaryText(context);
                final hairlineColor = VaultTheme.border(context).withValues(alpha: isDark ? 0.45 : 0.7);
                final portfolioIconColor = isDark ? const Color(0xFFC084FC) : Colors.purple.shade700;

                return RefreshIndicator(
                  onRefresh: _reloadData,
                  child: ListView(
                    key: const PageStorageKey('accounts_screen_scroll'),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                    children: [
                      // 1. Compact Hero Summary Block
                      Container(
                        padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
                        decoration: BoxDecoration(
                          gradient: isLumi ? ext?.masterBudgetGradient : null,
                          color: isLumi ? null : VaultTheme.surface(context),
                          borderRadius: BorderRadius.circular(isLumi ? 18 : 14),
                          border: Border.all(
                            color: isLumi
                                ? const Color(0xFFFF5C9D).withValues(alpha: isDark ? 0.35 : 0.25)
                                : VaultTheme.border(context),
                            width: 0.75,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    l10n?.accountsCashFlowTitle ?? (isThai ? 'กระแสเงินสดรวม' : 'Liquid Cash'),
                                    style: TextStyle(
                                      fontFamily: VaultTheme.fontFamily,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: heroTitleColor,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                FilledButton.tonalIcon(
                                  style: FilledButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                    minimumSize: const Size(0, 34),
                                  ),
                                  onPressed: _openAddAccountDialog,
                                  icon: const Icon(Icons.add, size: 16),
                                  label: Text(
                                    l10n?.accountsAddAccount ?? (isThai ? 'เพิ่มบัญชี' : 'Add Account'),
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                Money(totalCash).format(symbol: '฿'),
                                style: VaultTheme.tabular(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w800,
                                  color: VaultTheme.primaryText(context),
                                ),
                              ),
                            ),
                            if (portValue > 0 || totalCreditCardDebt > 0) ...[
                              const SizedBox(height: 10),
                              Divider(height: 1, thickness: 0.6, color: hairlineColor),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: _buildHeroSubMetric(
                                      context,
                                      label: l10n?.accountsPortfolioSummaryLabel ??
                                          (isThai ? 'พอร์ตลงทุน' : 'Portfolio'),
                                      value: Money(portValue).format(symbol: '฿'),
                                      valueColor: theme.colorScheme.primary,
                                    ),
                                  ),
                                  Container(
                                    width: 1,
                                    height: 26,
                                    margin: const EdgeInsets.symmetric(horizontal: 10),
                                    color: hairlineColor,
                                  ),
                                  Expanded(
                                    child: _buildHeroSubMetric(
                                      context,
                                      label: l10n?.accountsCreditCardDebtLabel ??
                                          (isThai ? 'ยอดบัตรเครดิต' : 'Credit Card Debt'),
                                      value: totalCreditCardDebt > 0
                                          ? '-${Money(totalCreditCardDebt).format(symbol: '฿')}'
                                          : '฿0.00',
                                      valueColor: totalCreditCardDebt > 0
                                          ? VaultTheme.negative(context)
                                          : VaultTheme.positive(context),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),

                      // 2. Domestic Bank Accounts (THB)
                      if (domesticThb.isNotEmpty) ...[
                        _buildSectionHeader(
                          context,
                          l10n?.accountsDomesticBankSection ??
                              (isThai ? 'บัญชีเงินบาทในประเทศ' : 'Domestic Bank Accounts (THB)'),
                          count: domesticThb.length,
                        ),
                        ..._withHairlineDividers(
                          context,
                          domesticThb.map((a) => _buildAccountTile(context, a, isThai, l10n)).toList(),
                        ),
                        const SizedBox(height: 18),
                      ],

                      // 3. Foreign Currency Deposit (FCD)
                      if (fcd.isNotEmpty) ...[
                        _buildSectionHeader(
                          context,
                          l10n?.accountsFcdSection ??
                              (isThai ? 'บัญชีเงินตราต่างประเทศ (FCD)' : 'Foreign Currency Deposit (FCD)'),
                          count: fcd.length,
                        ),
                        ..._withHairlineDividers(
                          context,
                          fcd.map((a) => _buildAccountTile(context, a, isThai, l10n)).toList(),
                        ),
                        const SizedBox(height: 18),
                      ],

                      // 4. Offshore Accounts
                      if (offshore.isNotEmpty) ...[
                        _buildSectionHeader(
                          context,
                          l10n?.accountsOffshoreSection ??
                              (isThai ? 'บัญชีต่างประเทศ (Offshore)' : 'Offshore Accounts'),
                          count: offshore.length,
                        ),
                        ..._withHairlineDividers(
                          context,
                          offshore.map((a) => _buildAccountTile(context, a, isThai, l10n)).toList(),
                        ),
                        const SizedBox(height: 18),
                      ],

                      // 5. Investment Portfolio Shortcut Row
                      if (portValue > 0) ...[
                        _buildSectionHeader(
                          context,
                          l10n?.accountsPortfolioSection ??
                              (isThai ? 'พอร์ตการลงทุน' : 'Investment Portfolio'),
                        ),
                        Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () async {
                              await Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => const PortfolioScreen()),
                              );
                              if (mounted) _reloadData();
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                              child: Row(
                                children: [
                                  Container(
                                    width: 36,
                                    height: 36,
                                    decoration: BoxDecoration(
                                      color: portfolioIconColor.withValues(alpha: isDark ? 0.2 : 0.12),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Icon(Icons.show_chart_rounded, color: portfolioIconColor, size: 20),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          l10n?.investments ?? (isThai ? 'การลงทุน' : 'Investments'),
                                          style: TextStyle(
                                            fontWeight: FontWeight.w600,
                                            fontSize: 14.5,
                                            color: VaultTheme.primaryText(context),
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          l10n?.accountsPortfolioSubtitle ??
                                              (isThai ? 'หุ้น, กองทุน, คริปโต, ทองคำ' : 'Stocks, funds, crypto, gold'),
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: VaultTheme.secondaryText(context),
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    Money(portValue).format(symbol: '฿'),
                                    style: VaultTheme.tabular(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 15,
                                      color: theme.colorScheme.primary,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(Icons.chevron_right, size: 18, color: VaultTheme.mutedText(context)),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                      ],

                      // 6. Credit Cards
                      if (creditCards.isNotEmpty) ...[
                        _buildSectionHeader(
                          context,
                          l10n?.accountsCreditCardsSection ?? (isThai ? 'บัตรเครดิต' : 'Credit Cards'),
                          count: creditCards.length,
                        ),
                        ..._withHairlineDividers(
                          context,
                          creditCards.map((a) => _buildCreditCardTile(context, a, isThai, l10n)).toList(),
                        ),
                        const SizedBox(height: 12),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeroSubMetric(
    BuildContext context, {
    required String label,
    required String value,
    required Color valueColor,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 11,
            color: VaultTheme.secondaryText(context),
          ),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: VaultTheme.tabular(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: valueColor,
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _withHairlineDividers(BuildContext context, List<Widget> tiles) {
    final hairlineColor = VaultTheme.border(context).withValues(
      alpha: VaultTheme.isDark(context) ? 0.45 : 0.65,
    );
    final result = <Widget>[];
    for (var i = 0; i < tiles.length; i++) {
      result.add(tiles[i]);
      if (i < tiles.length - 1) {
        result.add(Divider(height: 1, thickness: 0.6, indent: 48, color: hairlineColor));
      }
    }
    return result;
  }

  Widget _buildSectionHeader(BuildContext context, String title, {int? count}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: VaultTheme.secondaryText(context),
                  ),
                ),
              ),
              if (count != null)
                Text(
                  '$count',
                  style: VaultTheme.tabular(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: VaultTheme.mutedText(context),
                  ),
                ),
            ],
          ),
        ),
        Divider(
          height: 6,
          thickness: 0.7,
          color: VaultTheme.border(context).withValues(alpha: VaultTheme.isDark(context) ? 0.5 : 0.75),
        ),
      ],
    );
  }

  Widget _buildAccountTile(BuildContext context, Account account, bool isThai, AppLocalizations? l10n) {
    final isDark = VaultTheme.isDark(context);
    final theme = Theme.of(context);
    final positiveColor = VaultTheme.positive(context);

    final data = _balanceBreakdowns[account.id];
    final nativeSatang = data?.nativeBalanceSatang ?? 0;
    final thbSatang = data?.thbEquivalentSatang ?? 0;

    final isUsd = account.currencyCode == 'USD';
    final nativeMoney = Money(nativeSatang);
    final thbMoney = Money(thbSatang);
    final iconTint = isUsd ? positiveColor : theme.colorScheme.primary;

    return Builder(
      builder: (context) {

        return Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () async {
              await Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => AccountDetailScreen(account: account),
                ),
              );
              if (mounted) _reloadData();
            },
            onLongPress: () => _showEditAccountDialog(account, isThai),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
              child: Row(
                children: [
                  Builder(
                    builder: (context) {
                      final iconStr = account.icon ?? 'account_balance';
                      final isCustomImage = iconStr.startsWith('data:image');
                      if (isCustomImage) {
                        return ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: SizedBox(
                            width: 36,
                            height: 36,
                            child: CategoryIconHelper.buildIconWidget(iconStr, size: 36),
                          ),
                        );
                      }
                      return Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: iconTint.withValues(alpha: isDark ? 0.2 : 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Center(
                          child: CategoryIconHelper.buildIconWidget(
                            iconStr,
                            size: 20,
                            color: iconTint,
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 3,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              account.name,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14.5,
                                color: VaultTheme.primaryText(context),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (account.isDefault)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.primary.withValues(alpha: isDark ? 0.22 : 0.12),
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.star_rounded, size: 10, color: theme.colorScheme.primary),
                                    const SizedBox(width: 2),
                                    Flexible(
                                      child: Text(
                                        l10n?.accountsDefaultBadge ?? (isThai ? 'บัญชีหลัก' : 'Default'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w700,
                                          color: theme.colorScheme.primary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            if (isUsd)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                decoration: BoxDecoration(
                                  color: positiveColor.withValues(alpha: isDark ? 0.22 : 0.12),
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Text(
                                  'USD',
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w700,
                                    color: positiveColor,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        if (!account.isActive)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              l10n?.accountsInactiveBadge ?? (isThai ? 'ปิดใช้งาน' : 'Inactive'),
                              style: TextStyle(fontSize: 11, color: VaultTheme.mutedText(context)),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        nativeMoney.format(symbol: isUsd ? r'$' : '฿'),
                        style: VaultTheme.tabular(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                          color: VaultTheme.primaryText(context),
                        ),
                      ),
                      if (isUsd)
                        Padding(
                          padding: const EdgeInsets.only(top: 1),
                          child: Text(
                            '≈ ${thbMoney.format(symbol: '฿')}',
                            style: VaultTheme.tabular(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 2),
                  IconButton(
                    icon: Icon(Icons.more_vert, size: 18, color: VaultTheme.mutedText(context)),
                    tooltip: l10n?.accountsEditAccount ?? (isThai ? 'แก้ไขบัญชี' : 'Edit Account'),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 32, minHeight: 36),
                    onPressed: () => _showEditAccountDialog(account, isThai),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildCreditCardTile(BuildContext context, Account account, bool isThai, AppLocalizations? l10n) {
    final isDark = VaultTheme.isDark(context);
    final ccColor = isDark ? const Color(0xFFFB923C) : Colors.deepOrange.shade700;
    final positiveColor = VaultTheme.positive(context);
    final negativeColor = VaultTheme.negative(context);
    final closingDay = account.closingDay ?? 23;
    final dueDay = account.dueDay ?? 10;

    return Builder(
      builder: (context) {
        final summary = _ccSummaries[account.id];
        final debtSatang = summary?.totalDebtSatang ?? 0;
        final isDebt = debtSatang > 0;
        final debtMoney = Money(debtSatang);

        return Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => CreditCardSummaryScreen(account: account),
                ),
              );
            },
            onLongPress: () => _showEditAccountDialog(account, isThai),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
              child: Row(
                children: [
                  Builder(
                    builder: (context) {
                      final iconStr = account.icon ?? 'credit_card';
                      final isCustomImage = iconStr.startsWith('data:image');
                      if (isCustomImage) {
                        return ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: SizedBox(
                            width: 36,
                            height: 36,
                            child: CategoryIconHelper.buildIconWidget(iconStr, size: 36),
                          ),
                        );
                      }
                      return Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: ccColor.withValues(alpha: isDark ? 0.2 : 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Center(
                          child: CategoryIconHelper.buildIconWidget(
                            iconStr,
                            size: 20,
                            color: ccColor,
                          ),
                        ),
                      );
                    },
                  ),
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
                                account.name,
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14.5,
                                  color: VaultTheme.primaryText(context),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              isDebt ? '-${debtMoney.format(symbol: '฿')}' : '฿0.00',
                              style: VaultTheme.tabular(
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                                color: isDebt ? negativeColor : VaultTheme.primaryText(context),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                l10n?.accountsCardCycleInfo(closingDay, dueDay) ??
                                    (isThai ? 'ตัดรอบ $closingDay · ครบชำระ $dueDay' : 'Cutoff $closingDay · Due $dueDay'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: VaultTheme.secondaryText(context),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              isDebt
                                  ? (l10n?.accountsOutstandingLabel ?? (isThai ? 'ยอดคงค้าง' : 'Outstanding'))
                                  : (l10n?.accountsZeroBalanceLabel ?? (isThai ? 'ไม่มียอดค้าง' : 'No balance')),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: isDebt ? negativeColor : positiveColor,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 2),
                  IconButton(
                    icon: Icon(Icons.more_vert, size: 18, color: VaultTheme.mutedText(context)),
                    tooltip: l10n?.accountsEditAccount ?? (isThai ? 'แก้ไขบัญชี' : 'Edit Account'),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 32, minHeight: 36),
                    onPressed: () => _showEditAccountDialog(account, isThai),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _showEditAccountDialog(Account account, bool isThai) async {
    if (account.accountType == 'credit_card') {
      final changed = await EditCreditCardDialog.show(context, account: account);
      if (changed == true && mounted) {
        _reloadData();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 4),
            content: Text(isThai
                ? 'อัปเดตข้อมูลบัตรเครดิตสำเร็จ'
                : 'Credit card updated successfully'),
          ),
        );
      }
      return;
    }

    final controller = TextEditingController(text: account.name);
    String? editedIcon = account.icon;
    bool? confirmed;
    try {
      confirmed = await showAdaptiveFormModal<bool>(
      context: context,
      builder: (ctx, isBottomSheet) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final isDark = VaultTheme.isDark(ctx);
          final accent = VaultTheme.accent(ctx);
          final primaryText = VaultTheme.primaryText(ctx);
          final secondaryText = VaultTheme.secondaryText(ctx);
          final starColor = isDark ? Colors.amber.shade300 : Colors.amber.shade800;

          return AdaptiveFormModalShell(
            isBottomSheet: isBottomSheet,
            title: isThai ? 'แก้ไขบัญชี' : 'Edit Account',
            leadingIcon: Icons.account_balance_rounded,
            maxDialogWidth: 480,
            body: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    InkWell(
                      onTap: () async {
                        final chosen = await AppIconSelector.show(ctx, currentIcon: editedIcon);
                        if (chosen != null) {
                          setDlgState(() => editedIcon = chosen);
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
                          child: editedIcon != null
                              ? CategoryIconHelper.buildIconWidget(
                                  editedIcon,
                                  size: 24,
                                  color: accent,
                                )
                              : Icon(
                                  Icons.account_balance_rounded,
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
                            isThai ? 'แตะที่กล่องเพื่อเปลี่ยนไอคอน' : 'Tap to change icon',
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
                TextField(
                  controller: controller,
                  autofocus: true,
                  style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 14),
                  decoration: AdaptiveFormModalShell.inputDecoration(
                    ctx,
                    labelText: isThai ? 'ชื่อบัญชี' : 'Account Name',
                  ),
                ),
                const SizedBox(height: 12),
                if (!account.isDefault)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: VaultTheme.surfaceSubtle(ctx).withValues(alpha: isDark ? 0.45 : 0.6),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: VaultTheme.border(ctx).withValues(alpha: 0.6), width: 0.7),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.star_outline_rounded, color: starColor, size: 22),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isThai ? 'ตั้งเป็นบัญชีหลัก' : 'Set as Default Account',
                                style: TextStyle(
                                  fontFamily: VaultTheme.fontFamily,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: primaryText,
                                ),
                              ),
                              Text(
                                isThai
                                    ? 'จะแสดงเป็นตัวเลือกแรกเสมอเมื่อบันทึกรายการด่วน'
                                    : 'Will appear first in Quick Add by default',
                                style: TextStyle(
                                  fontFamily: VaultTheme.fontFamily,
                                  fontSize: 11.5,
                                  color: secondaryText,
                                ),
                              ),
                            ],
                          ),
                        ),
                        TextButton(
                          onPressed: () async {
                            await ref.read(accountsDaoProvider).setDefaultAccount(account.id);
                            if (ctx.mounted) {
                              Navigator.of(ctx).pop(false);
                            }
                            if (mounted) {
                              _reloadData();
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(isThai
                                      ? 'ตั้ง "${account.name}" เป็นบัญชีหลักแล้ว'
                                      : 'Set "${account.name}" as default account'),
                                ),
                              );
                            }
                          },
                          child: Text(isThai ? 'ตั้งค่าทันที' : 'Set now'),
                        ),
                      ],
                    ),
                  )
                else
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: starColor.withValues(alpha: isDark ? 0.16 : 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: starColor.withValues(alpha: 0.35), width: 0.8),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.star_rounded, color: starColor, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            isThai ? 'บัญชีนี้เป็นบัญชีหลักอยู่ในปัจจุบัน' : 'This is currently the default account',
                            style: TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: primaryText,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            footer: AdaptiveFormFooter(
              cancelLabel: isThai ? 'ยกเลิก' : 'Cancel',
              submitLabel: isThai ? 'บันทึก' : 'Save',
              onCancel: () => Navigator.of(ctx).pop(false),
              onSubmit: () {
                final trimmed = controller.text.trim();
                if (trimmed.isNotEmpty) {
                  Navigator.of(ctx).pop(true);
                }
              },
            ),
          );
        },
      ),
      );

      if (confirmed == true) {
        final trimmed = controller.text.trim();
        await ref.read(accountsDaoProvider).updateAccountName(account.id, trimmed, icon: editedIcon);
        if (mounted) {
          _reloadData();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              duration: const Duration(seconds: 4),
              content: Text(isThai
                  ? 'อัปเดตข้อมูลบัญชี "$trimmed" สำเร็จ'
                  : 'Account "$trimmed" updated successfully'),
            ),
          );
        }
      }
    } finally {
      WidgetsBinding.instance.addPostFrameCallback((_) => controller.dispose());
    }
  }
}
