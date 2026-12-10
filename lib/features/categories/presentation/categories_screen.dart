import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/daos/categories_dao.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/theme/vault_theme.dart';
import '../../../../core/widgets/category_color_helper.dart';
import '../../../../l10n/app_localizations.dart';
import 'category_form_dialog.dart';

class CategoriesScreen extends ConsumerStatefulWidget {
  const CategoriesScreen({super.key});

  @override
  ConsumerState<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends ConsumerState<CategoriesScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _showInactive = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _refresh() {
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final isLumi = VaultTheme.isLumi(context);
    final accentColor = VaultTheme.accent(context);
    final l10n = AppLocalizations.of(context);
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: VaultTheme.background(context),
      appBar: AppBar(
        backgroundColor: VaultTheme.surface(context),
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          l10n?.manageCategories ?? 'จัดการหมวดหมู่รายรับ-รายจ่าย',
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: VaultTheme.primaryText(context),
          ),
        ),
        actions: [
          Tooltip(
            message: _showInactive
                ? (isThai ? 'ซ่อนหมวดหมู่ที่ปิดใช้งาน' : 'Hide inactive categories')
                : (isThai ? 'แสดงหมวดหมู่ที่ปิดใช้งาน' : 'Show inactive categories'),
            child: IconButton(
              icon: Icon(
                _showInactive ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                color: _showInactive ? accentColor : VaultTheme.secondaryText(context),
              ),
              onPressed: () => setState(() => _showInactive = !_showInactive),
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(45),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 44,
                child: TabBar(
                  controller: _tabController,
                  indicatorColor: accentColor,
                  indicatorWeight: 2.5,
                  indicatorSize: TabBarIndicatorSize.label,
                  labelColor: accentColor,
                  unselectedLabelColor: VaultTheme.secondaryText(context),
                  dividerColor: Colors.transparent,
                  labelStyle: const TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                  unselectedLabelStyle: const TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                  ),
                  tabs: [
                    Tab(text: l10n?.expenseCategories ?? 'หมวดหมู่รายจ่าย'),
                    Tab(text: l10n?.incomeCategories ?? 'หมวดหมู่รายรับ'),
                  ],
                ),
              ),
              Divider(
                height: 1,
                thickness: 0.75,
                color: VaultTheme.border(context),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: accentColor,
        foregroundColor: theme.colorScheme.onPrimary,
        elevation: isLumi ? 2 : 1.5,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(isLumi ? 24 : 14)),
        onPressed: () async {
          final currentType = _tabController.index == 0 ? 'expense' : 'income';
          final created = await CategoryFormDialog.show(context, initialType: currentType);
          if (created != null) _refresh();
        },
        icon: const Icon(Icons.add),
        label: Text(l10n?.addNewCategory ?? 'เพิ่มหมวดหมู่ใหม่'),
      ),
      body: SafeArea(
        top: false,
        child: TabBarView(
          controller: _tabController,
          children: [
            _CategoryListView(
              categoryType: 'expense',
              showInactive: _showInactive,
              onChanged: _refresh,
            ),
            _CategoryListView(
              categoryType: 'income',
              showInactive: _showInactive,
              onChanged: _refresh,
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryListView extends ConsumerStatefulWidget {
  final String categoryType;
  final bool showInactive;
  final VoidCallback onChanged;

  const _CategoryListView({
    required this.categoryType,
    required this.showInactive,
    required this.onChanged,
  });

  @override
  ConsumerState<_CategoryListView> createState() => _CategoryListViewState();
}

class _CategoryListViewState extends ConsumerState<_CategoryListView> {
  List<Category>? _activeCategories;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void didUpdateWidget(covariant _CategoryListView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.categoryType != widget.categoryType ||
        oldWidget.showInactive != widget.showInactive) {
      _loadData();
    }
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final dao = ref.read(categoriesDaoProvider);
    try {
      final list = widget.showInactive
          ? await dao.getInactiveCategories(widget.categoryType)
          : await dao.getActiveCategories(widget.categoryType);
      if (mounted) {
        setState(() {
          _activeCategories = list;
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
    final dao = ref.watch(categoriesDaoProvider);
    final isExpense = widget.categoryType == 'expense';
    final l10n = AppLocalizations.of(context);
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final isDark = VaultTheme.isDark(context);
    final warningColor = isDark ? const Color(0xFFFFB74D) : const Color(0xFFC77700);

    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final categories = _activeCategories ?? [];

    if (categories.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                widget.showInactive ? Icons.visibility_off_outlined : Icons.category_outlined,
                size: 48,
                color: VaultTheme.mutedText(context),
              ),
              const SizedBox(height: 12),
              Text(
                widget.showInactive
                    ? (isThai ? 'ไม่มีหมวดหมู่ที่ถูกปิดใช้งาน' : 'No inactive categories')
                    : (isThai
                        ? 'ยังไม่มีหมวดหมู่สำหรับ${isExpense ? 'รายจ่าย' : 'รายรับ'}'
                        : 'No categories for ${isExpense ? 'Expense' : 'Income'}'),
                style: TextStyle(
                  fontFamily: VaultTheme.fontFamily,
                  color: VaultTheme.secondaryText(context),
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    if (widget.showInactive) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 920),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            children: [
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: warningColor.withValues(alpha: isDark ? 0.16 : 0.10),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: warningColor.withValues(alpha: 0.4),
                    width: 0.8,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline, size: 18, color: warningColor),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        isThai
                            ? 'หมวดหมู่เหล่านี้ถูกซ่อนอยู่ กดปุ่ม "กู้คืน" เพื่อเปิดใช้งานอีกครั้ง'
                            : 'These categories are hidden. Tap "Restore" to reactivate.',
                        style: TextStyle(
                          fontFamily: VaultTheme.fontFamily,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: warningColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  color: VaultTheme.surface(context),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: VaultTheme.border(context), width: 0.8),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    for (int i = 0; i < categories.length; i++)
                      _buildCategoryRow(
                        categories[i],
                        isThai,
                        l10n,
                        dao,
                        isLast: i == categories.length - 1,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 920),
        child: ReorderableListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
          itemCount: categories.length,
          onReorderItem: (oldIndex, newIndex) async {
            setState(() {
              final item = categories.removeAt(oldIndex);
              categories.insert(newIndex, item);
            });
            await dao.updateCategorySortOrders(categories.map((c) => c.id).toList());
            widget.onChanged();
          },
          itemBuilder: (context, index) {
            final cat = categories[index];
            return _buildCategoryRow(
              cat,
              isThai,
              l10n,
              dao,
              key: ValueKey(cat.id),
              isFirst: index == 0,
              isLast: index == categories.length - 1,
            );
          },
        ),
      ),
    );
  }

  Widget _buildCategoryRow(
    Category cat,
    bool isThai,
    AppLocalizations? l10n,
    CategoriesDao dao, {
    Key? key,
    bool isFirst = false,
    bool isLast = false,
  }) {
    final showInactive = widget.showInactive;
    final primaryName = isThai
        ? cat.nameTh
        : (cat.nameEn.trim().isNotEmpty ? cat.nameEn : cat.nameTh);
    final secondaryName =
        isThai ? cat.nameEn : (cat.nameEn.trim().isNotEmpty ? cat.nameTh : '');
    final radius = showInactive
        ? BorderRadius.zero
        : BorderRadius.vertical(
            top: isFirst ? const Radius.circular(14) : Radius.zero,
            bottom: isLast ? const Radius.circular(14) : Radius.zero,
          );

    return Material(
      key: key,
      color: showInactive
          ? VaultTheme.surface(context).withValues(alpha: 0.72)
          : VaultTheme.surface(context),
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: showInactive
            ? null
            : () async {
                final updated =
                    await CategoryFormDialog.show(context, category: cat);
                if (updated != null) {
                  widget.onChanged();
                  await _loadData();
                }
              },
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              top: isFirst && !showInactive
                  ? BorderSide(color: VaultTheme.border(context), width: 0.8)
                  : BorderSide.none,
              left: showInactive
                  ? BorderSide.none
                  : BorderSide(color: VaultTheme.border(context), width: 0.8),
              right: showInactive
                  ? BorderSide.none
                  : BorderSide(color: VaultTheme.border(context), width: 0.8),
              bottom: BorderSide(
                color: VaultTheme.border(context),
                width: isLast ? 0.8 : 0.65,
              ),
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: [
              CategoryColorHelper.buildCategorySquircleBadge(
                context,
                icon: cat.icon,
                color: CategoryColorHelper.getColor(
                  cat.color,
                  categoryName: cat.nameTh,
                  iconName: cat.icon,
                ),
                size: 40,
                iconSize: 20,
                isInactive: showInactive,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            primaryName,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: VaultTheme.fontFamily,
                              fontWeight: FontWeight.w700,
                              fontSize: 14.5,
                              color: showInactive
                                  ? VaultTheme.mutedText(context)
                                  : VaultTheme.primaryText(context),
                            ),
                          ),
                        ),
                        if (cat.isSystem) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: VaultTheme.surfaceSubtle(context),
                              borderRadius: BorderRadius.circular(5),
                              border: Border.all(
                                color: VaultTheme.border(context),
                                width: 0.6,
                              ),
                            ),
                            child: Text(
                              l10n?.defaultBadge ?? 'ค่าเริ่มต้น',
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: VaultTheme.secondaryText(context),
                              ),
                            ),
                          ),
                        ],
                        if (cat.categoryType == 'expense' && cat.excludeFromBudget) ...[
                          const SizedBox(width: 6),
                          Builder(
                            builder: (ctx) {
                              final isDark = VaultTheme.isDark(ctx);
                              final badgeColor = isDark
                                  ? const Color(0xFFFBBF24)
                                  : const Color(0xFFB45309);
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: badgeColor.withValues(alpha: isDark ? 0.18 : 0.12),
                                  borderRadius: BorderRadius.circular(5),
                                  border: Border.all(
                                    color: badgeColor.withValues(alpha: 0.45),
                                    width: 0.6,
                                  ),
                                ),
                                child: Text(
                                  l10n?.budgetExcludedBadge ??
                                      (isThai ? 'ยกเว้นจากงบ' : 'Excluded'),
                                  style: TextStyle(
                                    fontFamily: VaultTheme.fontFamily,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: badgeColor,
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
                      ],
                    ),
                    if (secondaryName.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        secondaryName,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: VaultTheme.fontFamily,
                          fontSize: 12,
                          color: VaultTheme.secondaryText(context),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (showInactive) ...[
                const SizedBox(width: 8),
                FilledButton.tonal(
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    foregroundColor: VaultTheme.accent(context),
                  ),
                  onPressed: () async {
                    await dao.restoreCategory(cat.id);
                    widget.onChanged();
                    await _loadData();
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          isThai
                              ? 'เปิดใช้งาน "${cat.nameTh}" แล้ว'
                              : 'Restored "$primaryName"',
                        ),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  },
                  child: Text(
                    l10n?.restoreCategory ?? 'กู้คืน',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
              ] else ...[
                const SizedBox(width: 24),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
