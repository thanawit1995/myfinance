import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../catalog/bank_catalog.dart';
import '../services/local_custom_icon_store.dart';
import '../theme/vault_theme.dart';
import 'category_icon_helper.dart';

/// Reusable icon picker sheet for Accounts, Assets, and Categories.
/// Supports local-only custom photo uploads (not synced/backed up) alongside
/// lightweight bank presets and Material icons.
class AppIconSelector extends StatelessWidget {
  final String? currentIcon;
  final ValueChanged<String> onSelected;

  const AppIconSelector({
    super.key,
    required this.currentIcon,
    required this.onSelected,
  });

  static Future<String?> show(BuildContext context, {String? currentIcon}) {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: VaultTheme.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.65,
        minChildSize: 0.4,
        maxChildSize: 0.9,
        expand: false,
        builder: (sheetCtx, scrollController) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: Colors.grey.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    isThai ? 'เลือกไอคอน' : 'Select Icon',
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: VaultTheme.primaryText(context),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: 6),

              // Local-only image upload (never synced or included in Time Machine backups)
              InkWell(
                onTap: () async {
                  final result = await FilePicker.platform.pickFiles(
                    type: FileType.image,
                    withData: true,
                  );
                  if (result == null || result.files.isEmpty) return;
                  final file = result.files.first;
                  Uint8List? bytes = file.bytes;
                  if (bytes == null && !kIsWeb && file.path != null) {
                    bytes = await File(file.path!).readAsBytes();
                  }
                  if (bytes == null) return;

                  final savedKey = await LocalCustomIconStore.saveCustomIconBytes(bytes);
                  if (savedKey != null && ctx.mounted) {
                    Navigator.pop(ctx, savedKey);
                  }
                },
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: VaultTheme.accent(context).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: VaultTheme.accent(context).withValues(alpha: 0.35),
                    ),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.add_photo_alternate_rounded,
                            color: VaultTheme.accent(context),
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              isThai
                                  ? 'อัปโหลดรูปภาพ (เก็บเฉพาะในเครื่องนี้)'
                                  : 'Upload Image (This Device Only)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontSize: 13.5,
                                fontWeight: FontWeight.bold,
                                color: VaultTheme.accent(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        isThai
                            ? 'เก็บเฉพาะในเครื่องนี้ ไม่ซิงก์ขึ้นคลาวด์และไม่รวมในสำรองข้อมูล'
                            : 'Stored locally on this device only (excluded from cloud backup)',
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: VaultTheme.fontFamily,
                          fontSize: 11,
                          color: VaultTheme.secondaryText(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),

              Expanded(
                child: ListView(
                  controller: scrollController,
                  children: [
                    // 1. Thai Banks, Credit Cards, Wallets & Brokers presets
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        isThai ? 'ธนาคาร & แอปการเงิน' : 'Banks & Finance Apps',
                        style: TextStyle(
                          fontFamily: VaultTheme.fontFamily,
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: VaultTheme.mutedText(context),
                        ),
                      ),
                    ),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: BankCatalog.all.map((preset) {
                        final key = BankCatalog.iconKey(preset.id);
                        final isSelected = currentIcon == key;
                        return Tooltip(
                          message: isThai ? preset.nameTh : preset.nameEn,
                          child: InkWell(
                            onTap: () => Navigator.pop(ctx, key),
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? VaultTheme.accent(context).withValues(alpha: 0.16)
                                    : VaultTheme.background(context),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isSelected
                                      ? VaultTheme.accent(context)
                                      : VaultTheme.border(context),
                                  width: isSelected ? 2 : 1,
                                ),
                              ),
                              child: Center(
                                child: CategoryIconHelper.buildIconWidget(key, size: 32),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),

                    // 2. Standard Category & General Material Icons
                    ...CategoryIconHelper.categorizedIcons.entries.map((group) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Text(
                              group.key,
                              style: TextStyle(
                                fontFamily: VaultTheme.fontFamily,
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: VaultTheme.mutedText(context),
                              ),
                            ),
                          ),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: group.value.map((iconName) {
                              final isSelected = currentIcon == iconName;
                              final iconData = CategoryIconHelper.getIcon(iconName);
                              return InkWell(
                                onTap: () => Navigator.pop(ctx, iconName),
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  width: 48,
                                  height: 48,
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? VaultTheme.accent(context).withValues(alpha: 0.15)
                                        : VaultTheme.background(context),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: isSelected
                                          ? VaultTheme.accent(context)
                                          : VaultTheme.border(context),
                                      width: isSelected ? 2 : 1,
                                    ),
                                  ),
                                  child: Center(
                                    child: Icon(
                                      iconData,
                                      size: 24,
                                      color: isSelected
                                          ? VaultTheme.accent(context)
                                          : VaultTheme.primaryText(context),
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 12),
                        ],
                      );
                    }),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return const SizedBox.shrink();
  }
}
