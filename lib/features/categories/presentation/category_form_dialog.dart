import 'package:drift/drift.dart' as drift;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../../core/database/app_database.dart';
import '../../../../core/database/database_provider.dart';
import '../../../../core/theme/vault_theme.dart';
import '../../../../core/widgets/adaptive_form_modal.dart';
import '../../../../core/widgets/category_color_helper.dart';
import '../../../../core/widgets/category_icon_helper.dart';
import '../../../core/widgets/app_dropdown.dart';

class CategoryFormDialog extends ConsumerStatefulWidget {
  final Category? categoryToEdit;
  final String? initialType; // 'expense' or 'income'
  final bool isBottomSheet;

  const CategoryFormDialog({
    super.key,
    this.categoryToEdit,
    this.initialType,
    this.isBottomSheet = false,
  });

  static Future<Category?> show(
    BuildContext context, {
    Category? category,
    String? initialType,
  }) {
    return showAdaptiveFormModal<Category?>(
      context: context,
      builder: (ctx, isBottomSheet) => CategoryFormDialog(
        categoryToEdit: category,
        initialType: initialType,
        isBottomSheet: isBottomSheet,
      ),
    );
  }

  @override
  ConsumerState<CategoryFormDialog> createState() => _CategoryFormDialogState();
}

class _CategoryFormDialogState extends ConsumerState<CategoryFormDialog> {
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _nameThController;
  late TextEditingController _nameEnController;
  late String _categoryType;

  final List<String> _commonIcons = CategoryIconHelper.allIcons;

  late String _selectedIcon;
  late Color _selectedColor;
  late bool _excludeFromBudget;

  @override
  void initState() {
    super.initState();
    final c = widget.categoryToEdit;
    _nameThController = TextEditingController(text: c?.nameTh ?? '');
    _nameEnController = TextEditingController(text: c?.nameEn ?? '');
    _categoryType = c?.categoryType ?? widget.initialType ?? 'expense';
    _selectedIcon = c?.icon ?? _commonIcons.first;
    _excludeFromBudget = c?.excludeFromBudget ?? false;
    _selectedColor = CategoryColorHelper.getColor(
      c?.color,
      categoryName: c?.nameTh,
      iconName: c?.icon,
    );
  }

  @override
  void dispose() {
    _nameThController.dispose();
    _nameEnController.dispose();
    super.dispose();
  }

  Future<void> _hideCategory() async {
    final existing = widget.categoryToEdit;
    if (existing == null) return;
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing.isSystem
            ? (isThai ? 'ซ่อนหมวดหมู่ค่าเริ่มต้น' : 'Hide Default Category')
            : (isThai ? 'ยืนยันการซ่อนหมวดหมู่' : 'Confirm Hide Category')),
        content: Text(
          isThai
              ? 'ต้องการซ่อนหมวดหมู่ "${existing.nameTh}" ไว้ก่อนหรือไม่?\n\nสามารถกู้คืนได้ตลอดเวลาจากเมนู "หมวดหมู่ที่ถูกซ่อน"'
              : 'Hide category "${existing.nameTh}"?\n\nYou can restore it anytime from hidden categories.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(isThai ? 'ยกเลิก' : 'Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: VaultTheme.accent(ctx),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(isThai ? 'ซ่อนหมวดหมู่' : 'Hide'),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      final dao = ref.read(categoriesDaoProvider);
      await dao.deactivateCategory(existing.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isThai
                ? 'ซ่อนหมวดหมู่ "${existing.nameTh}" แล้ว'
                : 'Hidden category "${existing.nameTh}"'),
            behavior: SnackBarBehavior.floating,
          ),
        );
        Navigator.of(context).pop(existing);
      }
    }
  }

  Future<void> _deleteCategory() async {
    final existing = widget.categoryToEdit;
    if (existing == null || existing.isSystem) return;
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isThai ? 'ยืนยันลบหมวดหมู่' : 'Confirm Delete Category'),
        content: Text(
          isThai
              ? 'คุณต้องการลบหมวดหมู่ "${existing.nameTh}" ใช่หรือไม่?\n\n(รายการธุรกรรมเดิมที่เคยบันทึกไว้จะไม่สูญหาย)'
              : 'Do you want to delete category "${existing.nameTh}"?\n\n(Existing recorded transactions will not be lost)',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(isThai ? 'ยกเลิก' : 'Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: VaultTheme.negative(ctx),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(isThai ? 'ลบหมวดหมู่' : 'Delete'),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      final dao = ref.read(categoriesDaoProvider);
      await dao.softDeleteCategory(existing.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isThai
                ? 'ลบหมวดหมู่ "${existing.nameTh}" แล้ว'
                : 'Deleted category "${existing.nameTh}"'),
            behavior: SnackBarBehavior.floating,
          ),
        );
        Navigator.of(context).pop(existing);
      }
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final dao = ref.read(categoriesDaoProvider);
    final nameTh = _nameThController.text.trim();
    final nameEn = _nameEnController.text.trim().isNotEmpty
        ? _nameEnController.text.trim()
        : nameTh;
    final now = DateTime.now();

    if (widget.categoryToEdit == null) {
      // Create
      final colorHex = CategoryColorHelper.toHex(_selectedColor);
      final newId = const Uuid().v4();
      await dao.createCategory(
        CategoriesCompanion.insert(
          id: newId,
          nameTh: nameTh,
          nameEn: nameEn,
          categoryType: _categoryType,
          icon: drift.Value(_selectedIcon),
          color: drift.Value(colorHex),
          isSystem: const drift.Value(false),
          isActive: const drift.Value(true),
          excludeFromBudget: drift.Value(_categoryType == 'expense' ? _excludeFromBudget : false),
          createdAt: now,
          updatedAt: now,
        ),
      );
      ref.read(transactionsVersionProvider.notifier).state++;

      final created = await dao.getCategoryById(newId);
      if (mounted) {
        Navigator.of(context).pop(created);
      }
    } else {
      // Update
      final existing = widget.categoryToEdit!;
      final colorHex = CategoryColorHelper.toHex(_selectedColor);
      await dao.updateCategory(
        existing.toCompanion(true).copyWith(
          nameTh: drift.Value(nameTh),
          nameEn: drift.Value(nameEn),
          categoryType: drift.Value(_categoryType),
          icon: drift.Value(_selectedIcon),
          color: drift.Value(colorHex),
          excludeFromBudget: drift.Value(_categoryType == 'expense' ? _excludeFromBudget : false),
          syncVersion: drift.Value(existing.syncVersion + 1),
          updatedAt: drift.Value(now),
        ),
      );
      ref.read(transactionsVersionProvider.notifier).state++;

      final updated = await dao.getCategoryById(existing.id);
      if (mounted) {
        Navigator.of(context).pop(updated);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.categoryToEdit != null;
    final isSystem = widget.categoryToEdit?.isSystem ?? false;
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final isDark = VaultTheme.isDark(context);
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final border = VaultTheme.border(context);
    final surface = VaultTheme.surface(context);
    final surfaceSubtle = VaultTheme.surfaceSubtle(context);
    final accent = VaultTheme.accent(context);
    final warnColor = isDark ? const Color(0xFFFFB74D) : const Color(0xFFD97706);
    final dangerColor = VaultTheme.negative(context);

    return AdaptiveFormModalShell(
      isBottomSheet: widget.isBottomSheet,
      title: isEditing
          ? (isThai ? 'แก้ไขหมวดหมู่' : 'Edit Category')
          : (isThai ? 'สร้างหมวดหมู่ใหม่' : 'New Category'),
      leadingIcon: Icons.category_rounded,
      maxDialogWidth: 560,
      body: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppDropdownFormField<String>(
              initialValue: _categoryType,
              isExpanded: true,
              dropdownColor: surface,
              style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 13.5),
              decoration: AdaptiveFormModalShell.inputDecoration(
                context,
                labelText: isThai ? 'ประเภทหมวดหมู่' : 'Category Type',
              ),
              items: [
                DropdownMenuItem(
                  value: 'expense',
                  child: Text(isThai ? 'รายจ่าย (Expense)' : 'Expense'),
                ),
                DropdownMenuItem(
                  value: 'income',
                  child: Text(isThai ? 'รายรับ (Income)' : 'Income'),
                ),
              ],
              onChanged: (val) {
                if (val != null) setState(() => _categoryType = val);
              },
            ),
            if (_categoryType == 'expense') ...[
              const SizedBox(height: 10),
              Material(
                color: surfaceSubtle.withValues(alpha: isDark ? 0.35 : 0.45),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: _excludeFromBudget
                        ? (isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706)).withValues(alpha: 0.65)
                        : border.withValues(alpha: 0.7),
                    width: 0.9,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: const Key('category_fix_cost_toggle_row'),
                  onTap: () => setState(() => _excludeFromBudget = !_excludeFromBudget),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 44),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      child: Row(
                        children: [
                          Icon(
                            Icons.filter_alt_off_outlined,
                            size: 17,
                            color: _excludeFromBudget
                                ? (isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706))
                                : secondaryText,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              isThai ? 'Fix Cost (ไม่นับรวมงบเดือน)' : 'Fix Cost (Exclude from budget)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: primaryText,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Switch.adaptive(
                            key: const Key('category_fix_cost_switch'),
                            value: _excludeFromBudget,
                            activeThumbColor: isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706),
                            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            onChanged: (val) => setState(() => _excludeFromBudget = val),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            TextFormField(
              controller: _nameThController,
              style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 14),
              decoration: AdaptiveFormModalShell.inputDecoration(
                context,
                labelText: isThai ? 'ชื่อหมวดหมู่ (ภาษาไทย) *' : 'Thai Name *',
                hintText: isThai ? 'เช่น ค่าอาหาร, กาแฟ, เงินเดือน' : 'e.g. ค่าอาหาร, กาแฟ',
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? (isThai ? 'กรุณาระบุชื่อ' : 'Please enter name') : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _nameEnController,
              style: TextStyle(fontFamily: VaultTheme.fontFamily, color: primaryText, fontSize: 14),
              decoration: AdaptiveFormModalShell.inputDecoration(
                context,
                labelText: isThai ? 'ชื่อภาษาอังกฤษ (English Name)' : 'English Name',
                hintText: isThai ? 'เช่น Food, Coffee, Salary' : 'e.g. Food, Coffee, Salary',
              ),
            ),
            const SizedBox(height: 14),
            Center(
              child: Column(
                children: [
                  CategoryColorHelper.buildCategorySquircleBadge(
                    context,
                    icon: _selectedIcon,
                    color: _selectedColor,
                    size: 56,
                    iconSize: 27,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    isThai ? 'ตัวอย่างการแสดงผลไอคอน' : 'Icon Preview',
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 11.5,
                      color: secondaryText,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Text(
              isThai ? 'เลือกสีประจำหมวดหมู่' : 'Choose Category Color',
              style: TextStyle(
                fontFamily: VaultTheme.fontFamily,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: primaryText,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: CategoryColorHelper.palette.map((c) {
                final isSelected = c.toARGB32() == _selectedColor.toARGB32();
                return InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => setState(() => _selectedColor = c),
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: c,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isSelected ? primaryText : border.withValues(alpha: 0.6),
                        width: isSelected ? 2.2 : 1.0,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: c.withValues(alpha: 0.30),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: isSelected
                        ? const Icon(Icons.check, size: 18, color: Colors.white)
                        : null,
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            Text(
              isThai ? 'เลือกไอคอนสัญลักษณ์' : 'Choose an icon',
              style: TextStyle(
                fontFamily: VaultTheme.fontFamily,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: primaryText,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              height: 220,
              decoration: BoxDecoration(
                color: surfaceSubtle.withValues(alpha: isDark ? 0.35 : 0.30),
                border: Border.all(color: border.withValues(alpha: 0.7), width: 0.8),
                borderRadius: BorderRadius.circular(12),
              ),
              child: ListView(
                padding: const EdgeInsets.all(10),
                children: CategoryIconHelper.categorizedIcons.entries.map((entry) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                        child: Text(
                          entry.key,
                          style: TextStyle(
                            fontFamily: VaultTheme.fontFamily,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: accent,
                          ),
                        ),
                      ),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: entry.value.map((iconName) {
                          final isSelected = iconName == _selectedIcon;
                          return InkWell(
                            onTap: () => setState(() => _selectedIcon = iconName),
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              padding: const EdgeInsets.all(7),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? _selectedColor.withValues(alpha: isDark ? 0.25 : 0.16)
                                    : surface,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: isSelected ? _selectedColor : border.withValues(alpha: 0.65),
                                  width: isSelected ? 1.8 : 0.8,
                                ),
                              ),
                              child: Icon(
                                CategoryIconHelper.getIcon(iconName),
                                size: 21,
                                color: isSelected ? _selectedColor : secondaryText,
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 8),
                    ],
                  );
                }).toList(),
              ),
            ),
            if (isEditing) ...[
              const SizedBox(height: 16),
              Divider(height: 1, color: border.withValues(alpha: 0.7)),
              const SizedBox(height: 12),
              Text(
                isThai ? 'การจัดการหมวดหมู่' : 'Category Actions',
                style: TextStyle(
                  fontFamily: VaultTheme.fontFamily,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: secondaryText,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: warnColor,
                      side: BorderSide(color: warnColor.withValues(alpha: 0.65)),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    ),
                    icon: const Icon(Icons.visibility_off_outlined, size: 17),
                    label: Text(isThai ? 'ซ่อนหมวดหมู่นี้' : 'Hide Category'),
                    onPressed: _hideCategory,
                  ),
                  if (!isSystem)
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: dangerColor,
                        side: BorderSide(color: dangerColor.withValues(alpha: 0.65)),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      ),
                      icon: const Icon(Icons.delete_outline_rounded, size: 17),
                      label: Text(isThai ? 'ลบหมวดหมู่นี้' : 'Delete Category'),
                      onPressed: _deleteCategory,
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
      footer: AdaptiveFormFooter(
        cancelLabel: isThai ? 'ยกเลิก' : 'Cancel',
        submitLabel: isEditing
            ? (isThai ? 'บันทึกการแก้ไข' : 'Save Changes')
            : (isThai ? 'สร้างหมวดหมู่' : 'Create Category'),
        onCancel: () => Navigator.of(context).pop(),
        onSubmit: _save,
      ),
    );
  }
}
