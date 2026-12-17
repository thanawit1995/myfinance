import 'dart:io';
import 'dart:ui' show ImageFilter;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/database/daos/budgets_dao.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/services/widget_config.dart';
import '../../../core/services/widget_service.dart';
import '../../../core/services/widget_snapshot_builder.dart';
import '../../../core/theme/app_theme_style.dart';
import '../../../core/theme/vault_theme.dart';
import '../../../l10n/app_localizations.dart';
import '../../budget/data/special_project_mode_provider.dart';

enum _PreviewWidgetSize { w4x2, w2x2, w4x1 }

/// Settings screen to customize Android Home Screen widget background,
/// transparency (0%-100%), and text contrast with live 4x2 / 2x2 / 4x1 preview.
class WidgetSettingsScreen extends ConsumerStatefulWidget {
  final AppThemeStyle? themeStyle;
  final ThemeMode? themeMode;

  const WidgetSettingsScreen({
    super.key,
    this.themeStyle,
    this.themeMode,
  });

  @override
  ConsumerState<WidgetSettingsScreen> createState() =>
      _WidgetSettingsScreenState();
}

class _WidgetSettingsScreenState extends ConsumerState<WidgetSettingsScreen> {
  WidgetConfig _config = const WidgetConfig();
  WidgetSnapshot? _snapshot;
  _PreviewWidgetSize _previewSize = _PreviewWidgetSize.w4x2;
  bool _isLoading = true;
  bool _isSaving = false;
  Locale? _lastLocale;

  @override
  void initState() {
    super.initState();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final locale = Localizations.localeOf(context);
    if (_lastLocale != locale) {
      _lastLocale = locale;
      _loadInitial();
    }
  }

  Future<void> _loadInitial() async {
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    try {
      final config = await WidgetConfigStore.load();
      final snapshot = await WidgetService.buildSnapshotFromDatabase(
        budgetsDao: ref.read(budgetsDaoProvider),
        transactionsDao: ref.read(transactionsDaoProvider),
        categoriesDao: ref.read(categoriesDaoProvider),
        projectsDao: ref.read(projectsDaoProvider),
        specialProjectState: ref.read(specialProjectModeProvider),
        isThai: isThai,
      );
      if (mounted) {
        setState(() {
          _config = config;
          _snapshot = snapshot;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _snapshot = WidgetSnapshotBuilder.build(
            now: DateTime.now(),
            budgetOverview: const MonthlyBudgetOverview(
              totalBudgetLimitSatang: 0,
              totalCountedSpentSatang: 0,
              totalExcludedSpentSatang: 0,
              totalCategoryExcludedSpentSatang: 0,
              totalProjectExcludedSpentSatang: 0,
              remainingBudgetSatang: 0,
              budgetedCategories: [],
              unbudgetedCategories: [],
              excludedCategories: [],
              excludedCategoryCount: 0,
              dailyCountedExpenses: {},
            ),
            recentExpenseTransactions: const [],
            categoriesById: const {},
            isThai: isThai,
          );
          _isLoading = false;
        });
      }
    }
  }

  AppThemeStyle _effectiveThemeStyle(BuildContext context) {
    if (widget.themeStyle != null) return widget.themeStyle!;
    return VaultTheme.isLumi(context)
        ? AppThemeStyle.lumi
        : AppThemeStyle.vault;
  }

  ThemeMode _effectiveThemeMode(BuildContext context) {
    if (widget.themeMode != null) return widget.themeMode!;
    return VaultTheme.isDark(context) ? ThemeMode.dark : ThemeMode.light;
  }

  Future<void> _applyConfig(
    WidgetConfig next, {
    bool showConfirmation = false,
  }) async {
    setState(() {
      _config = next;
      _isSaving = showConfirmation;
    });
    final isThai = Localizations.localeOf(context).languageCode == 'th';
    final isDark = VaultTheme.isDark(context);
    final style = _effectiveThemeStyle(context);
    final mode = _effectiveThemeMode(context);
    final l10n = AppLocalizations.of(context);

    try {
      await WidgetConfigStore.save(next);
      final fresh = await WidgetService.syncFromDatabase(
        budgetsDao: ref.read(budgetsDaoProvider),
        transactionsDao: ref.read(transactionsDaoProvider),
        categoriesDao: ref.read(categoriesDaoProvider),
        projectsDao: ref.read(projectsDaoProvider),
        specialProjectState: ref.read(specialProjectModeProvider),
        themeStyle: style,
        themeMode: mode,
        isDark: isDark,
        isThai: isThai,
        overrideConfig: next,
      );
      if (mounted) {
        setState(() {
          _snapshot = fresh;
          _isSaving = false;
        });
        if (showConfirmation) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                l10n?.homeWidgetUpdatedMessage ??
                    'อัปเดต Widget หน้าจอหลักเรียบร้อยแล้ว',
              ),
              backgroundColor: VaultTheme.positive(context),
            ),
          );
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _showCustomColorDialog() async {
    final l10n = AppLocalizations.of(context)!;
    final controller = TextEditingController(text: _config.customColorHex);
    String activeHex = _config.customColorHex;

    const extendedPalette = <String>[
      '#FFEBF3',
      '#FFD6E7',
      '#FFF6E5',
      '#FEF08A',
      '#DCF1FF',
      '#BAE6FD',
      '#E6FAF0',
      '#BBF7D0',
      '#F3ECFF',
      '#DDD6FE',
      '#FFFFFF',
      '#F3F4F6',
      '#334155',
      '#1A1E21',
      '#22162E',
      '#0D2847',
    ];

    final pickedHex = await showDialog<String>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              backgroundColor: VaultTheme.surface(ctx),
              title: Text(
                l10n.homeWidgetCustomColorTitle,
                style: TextStyle(
                  fontFamily: VaultTheme.fontFamily,
                  fontWeight: FontWeight.w700,
                  color: VaultTheme.primaryText(ctx),
                ),
              ),
              content: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 340),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: extendedPalette.map((hex) {
                        final color = WidgetConfig.parseColor(hex);
                        final isSelected = activeHex.toUpperCase() == hex;
                        return InkWell(
                          onTap: () {
                            setDialogState(() {
                              activeHex = hex;
                              controller.text = hex;
                            });
                          },
                          borderRadius: BorderRadius.circular(24),
                          child: Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: color,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: isSelected
                                    ? VaultTheme.accent(ctx)
                                    : VaultTheme.border(ctx),
                                width: isSelected ? 3 : 1,
                              ),
                            ),
                            child: isSelected
                                ? Icon(
                                    Icons.check_rounded,
                                    size: 20,
                                    color: WidgetConfig.isDarkHex(hex)
                                        ? Colors.white
                                        : Colors.black87,
                                  )
                                : null,
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: controller,
                      decoration: InputDecoration(
                        hintText: l10n.homeWidgetColorHexHint,
                        prefixIcon: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              color: WidgetConfig.parseColor(activeHex),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: VaultTheme.border(ctx),
                              ),
                            ),
                          ),
                        ),
                      ),
                      onChanged: (val) {
                        final normalized =
                            WidgetConfig.normalizeHex(val, fallback: '');
                        if (normalized.isNotEmpty) {
                          setDialogState(() => activeHex = normalized);
                        }
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: Text(l10n.cancel),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(ctx).pop(activeHex),
                  child: Text(l10n.save),
                ),
              ],
            );
          },
        );
      },
    );

    controller.dispose();
    if (pickedHex != null && mounted) {
      final nextOpacity = _config.opacity == 0 ? 85 : _config.opacity;
      await _applyConfig(
        _config.copyWith(
          bgMode: WidgetBgMode.custom,
          customColorHex: pickedHex,
          opacity: nextOpacity,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isAndroidDevice = !kIsWeb && Platform.isAndroid;

    return Scaffold(
      backgroundColor: VaultTheme.background(context),
      appBar: AppBar(
        backgroundColor: VaultTheme.surface(context),
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          l10n.homeWidgetSettingsTitle,
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: VaultTheme.primaryText(context),
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(
            height: 1,
            thickness: 0.75,
            color: VaultTheme.border(context),
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: _isLoading
            ? Center(
                child: CircularProgressIndicator(
                  color: VaultTheme.accent(context),
                ),
              )
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!isAndroidDevice) ...[
                          _buildAndroidNoticeBanner(context, l10n),
                          const SizedBox(height: 14),
                        ],

                        // Live Preview Section
                        _buildSectionTitle(
                          context,
                          l10n.homeWidgetPreviewLabel,
                        ),
                        const SizedBox(height: 8),
                        _buildPreviewSizeSelector(context, l10n),
                        const SizedBox(height: 10),
                        _buildWallpaperPreviewStage(context),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.touch_app_rounded,
                              size: 15,
                              color: VaultTheme.secondaryText(context),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                l10n.homeWidgetTapHint,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontFamily: VaultTheme.fontFamily,
                                  fontSize: 12,
                                  color: VaultTheme.secondaryText(context),
                                  height: 1.35,
                                ),
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 20),

                        // Customization Controls Card
                        _buildControlsCard(context, l10n),

                        const SizedBox(height: 18),

                        // Action Buttons
                        SizedBox(
                          height: 48,
                          child: FilledButton.icon(
                            onPressed: _isSaving
                                ? null
                                : () => _applyConfig(
                                      _config,
                                      showConfirmation: true,
                                    ),
                            icon: _isSaving
                                ? SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onPrimary,
                                    ),
                                  )
                                : const Icon(Icons.widgets_rounded, size: 19),
                            label: Text(l10n.homeWidgetApplyButton),
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          height: 46,
                          child: OutlinedButton(
                            onPressed: _isSaving
                                ? null
                                : () => _applyConfig(
                                      const WidgetConfig(),
                                      showConfirmation: true,
                                    ),
                            child: Text(l10n.homeWidgetResetDefault),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildAndroidNoticeBanner(
    BuildContext context,
    AppLocalizations l10n,
  ) {
    final isDark = VaultTheme.isDark(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: VaultTheme.surfaceSubtle(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: VaultTheme.border(context)),
      ),
      child: Row(
        children: [
          Icon(
            Icons.phone_android_rounded,
            size: 20,
            color: isDark
                ? const Color(0xFF7DD3FC)
                : const Color(0xFF0284C7),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              l10n.homeWidgetAndroidOnlyNote,
              style: TextStyle(
                fontFamily: VaultTheme.fontFamily,
                fontSize: 12.5,
                color: VaultTheme.secondaryText(context),
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(BuildContext context, String text) {
    return Text(
      text,
      style: TextStyle(
        fontFamily: VaultTheme.fontFamily,
        fontSize: 13.5,
        fontWeight: FontWeight.w700,
        color: VaultTheme.secondaryText(context),
      ),
    );
  }

  Widget _buildPreviewSizeSelector(
    BuildContext context,
    AppLocalizations l10n,
  ) {
    final options = <(_PreviewWidgetSize, String)>[
      (_PreviewWidgetSize.w4x2, l10n.homeWidgetSize4x2),
      (_PreviewWidgetSize.w2x2, l10n.homeWidgetSize2x2),
      (_PreviewWidgetSize.w4x1, l10n.homeWidgetSize4x1),
    ];

    return Row(
      children: options.map((entry) {
        final selected = _previewSize == entry.$1;
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: InkWell(
              onTap: () => setState(() => _previewSize = entry.$1),
              borderRadius: BorderRadius.circular(14),
              child: Container(
                height: 44,
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: selected
                      ? VaultTheme.accent(context)
                      : VaultTheme.surface(context),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: selected
                        ? VaultTheme.accent(context)
                        : VaultTheme.border(context),
                  ),
                ),
                child: Text(
                  entry.$2,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: selected
                        ? Theme.of(context).colorScheme.onPrimary
                        : VaultTheme.primaryText(context),
                  ),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildWallpaperPreviewStage(BuildContext context) {
    final isDark = VaultTheme.isDark(context);
    final isLumi = _effectiveThemeStyle(context) == AppThemeStyle.lumi;

    final List<Color> wallpaperGradient;
    if (isLumi) {
      wallpaperGradient = isDark
          ? const [Color(0xFF160F24), Color(0xFF28173A), Color(0xFF341A33)]
          : const [Color(0xFFFFF1E6), Color(0xFFFFDCEB), Color(0xFFFFF6CE)];
    } else {
      wallpaperGradient = isDark
          ? const [Color(0xFF0E1217), Color(0xFF192029), Color(0xFF242B35)]
          : const [Color(0xFFFBF5E9), Color(0xFFEFE1C7), Color(0xFFE5D2B2)];
    }

    final snapshot = _snapshot!;

    Widget previewCard;
    switch (_previewSize) {
      case _PreviewWidgetSize.w4x2:
        previewCard = _WidgetLivePreviewCard(
          size: _PreviewWidgetSize.w4x2,
          snapshot: snapshot,
          config: _config,
          isDark: isDark,
          isLumi: isLumi,
        );
        break;
      case _PreviewWidgetSize.w2x2:
        previewCard = Align(
          alignment: Alignment.center,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 215),
            child: _WidgetLivePreviewCard(
              size: _PreviewWidgetSize.w2x2,
              snapshot: snapshot,
              config: _config,
              isDark: isDark,
              isLumi: isLumi,
            ),
          ),
        );
        break;
      case _PreviewWidgetSize.w4x1:
        previewCard = _WidgetLivePreviewCard(
          size: _PreviewWidgetSize.w4x1,
          snapshot: snapshot,
          config: _config,
          isDark: isDark,
          isLumi: isLumi,
        );
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: VaultTheme.border(context)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: wallpaperGradient,
        ),
      ),
      child: previewCard,
    );
  }

  Widget _buildControlsCard(BuildContext context, AppLocalizations l10n) {
    final bgModeOptions = <(WidgetBgMode, String)>[
      (WidgetBgMode.theme, l10n.homeWidgetBgTheme),
      (WidgetBgMode.transparent, l10n.homeWidgetBgTransparent),
      (WidgetBgMode.glass, l10n.homeWidgetBgGlass),
    ];

    final toneOptions = <(WidgetTextTone, String)>[
      (WidgetTextTone.auto, l10n.homeWidgetToneAuto),
      (WidgetTextTone.dark, l10n.homeWidgetToneDark),
      (WidgetTextTone.light, l10n.homeWidgetToneLight),
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: VaultTheme.surface(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: VaultTheme.border(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Background Mode
          _buildSectionTitle(context, l10n.homeWidgetBgModeTitle),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: bgModeOptions.map((item) {
              final selected = _config.bgMode == item.$1;
              return InkWell(
                onTap: () {
                  final int nextOpacity;
                  switch (item.$1) {
                    case WidgetBgMode.theme:
                      nextOpacity = 100;
                      break;
                    case WidgetBgMode.transparent:
                      nextOpacity = 0;
                      break;
                    case WidgetBgMode.glass:
                      nextOpacity = 35;
                      break;
                    case WidgetBgMode.custom:
                      nextOpacity = _config.opacity;
                      break;
                  }
                  _applyConfig(
                    _config.copyWith(bgMode: item.$1, opacity: nextOpacity),
                  );
                },
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? VaultTheme.accent(context)
                        : VaultTheme.background(context),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: selected
                          ? VaultTheme.accent(context)
                          : VaultTheme.border(context),
                    ),
                  ),
                  child: Text(
                    item.$2,
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: selected
                          ? Theme.of(context).colorScheme.onPrimary
                          : VaultTheme.primaryText(context),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),

          const SizedBox(height: 18),
          Divider(height: 1, color: VaultTheme.border(context)),
          const SizedBox(height: 16),

          // 2. Custom Color Swatches + More
          _buildSectionTitle(context, l10n.homeWidgetCustomColorTitle),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ...WidgetConfig.presetColors.map((hex) {
                final selected = _config.bgMode == WidgetBgMode.custom &&
                    _config.customColorHex.toUpperCase() == hex.toUpperCase();
                final swatchColor = WidgetConfig.parseColor(hex);
                return InkWell(
                  onTap: () {
                    final nextOpacity =
                        _config.opacity == 0 ? 85 : _config.opacity;
                    _applyConfig(
                      _config.copyWith(
                        bgMode: WidgetBgMode.custom,
                        customColorHex: hex,
                        opacity: nextOpacity,
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(24),
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: swatchColor,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: selected
                            ? VaultTheme.accent(context)
                            : VaultTheme.border(context),
                        width: selected ? 3 : 1.2,
                      ),
                    ),
                    child: selected
                        ? Icon(
                            Icons.check_rounded,
                            size: 20,
                            color: WidgetConfig.isDarkHex(hex)
                                ? Colors.white
                                : Colors.black87,
                          )
                        : null,
                  ),
                );
              }),
              InkWell(
                onTap: _showCustomColorDialog,
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: VaultTheme.background(context),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: VaultTheme.border(context)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.colorize_rounded,
                        size: 18,
                        color: VaultTheme.accent(context),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        l10n.homeWidgetCustomColorOther,
                        style: TextStyle(
                          fontFamily: VaultTheme.fontFamily,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: VaultTheme.primaryText(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 18),
          Divider(height: 1, color: VaultTheme.border(context)),
          const SizedBox(height: 16),

          // 3. Opacity Slider (0%-100%)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildSectionTitle(context, l10n.homeWidgetOpacityTitle),
              Text(
                '${_config.opacity}%',
                style: VaultTheme.tabular(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: VaultTheme.primaryText(context),
                ),
              ),
            ],
          ),
          Slider(
            value: _config.opacity.toDouble(),
            min: 0,
            max: 100,
            divisions: 20,
            activeColor: VaultTheme.accent(context),
            onChanged: (val) {
              final nextOpacity = val.round().clamp(0, 100);
              var nextMode = _config.bgMode;
              if (nextOpacity == 0) {
                nextMode = WidgetBgMode.transparent;
              } else if (nextMode == WidgetBgMode.transparent) {
                nextMode = WidgetBgMode.glass;
              }
              setState(() {
                _config = _config.copyWith(
                  bgMode: nextMode,
                  opacity: nextOpacity,
                );
              });
            },
            onChangeEnd: (val) {
              _applyConfig(_config);
            },
          ),

          const SizedBox(height: 10),
          Divider(height: 1, color: VaultTheme.border(context)),
          const SizedBox(height: 16),

          // 4. Text Color Tone
          _buildSectionTitle(context, l10n.homeWidgetTextToneTitle),
          const SizedBox(height: 10),
          Row(
            children: toneOptions.map((item) {
              final selected = _config.textTone == item.$1;
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: InkWell(
                    onTap: () => _applyConfig(
                      _config.copyWith(textTone: item.$1),
                    ),
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      height: 44,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      decoration: BoxDecoration(
                        color: selected
                            ? VaultTheme.accent(context)
                            : VaultTheme.background(context),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: selected
                              ? VaultTheme.accent(context)
                              : VaultTheme.border(context),
                        ),
                      ),
                      child: Text(
                        item.$2,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: VaultTheme.fontFamily,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: selected
                              ? Theme.of(context).colorScheme.onPrimary
                              : VaultTheme.primaryText(context),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

class _WidgetLivePreviewCard extends StatelessWidget {
  final _PreviewWidgetSize size;
  final WidgetSnapshot snapshot;
  final WidgetConfig config;
  final bool isDark;
  final bool isLumi;

  const _WidgetLivePreviewCard({
    required this.size,
    required this.snapshot,
    required this.config,
    required this.isDark,
    required this.isLumi,
  });

  @override
  Widget build(BuildContext context) {
    final isProj = snapshot.isSpecialProject;
    final alpha = config.opacity / 100.0;
    final useLightText =
        config.resolveUseLightText(systemOrThemeIsDark: isDark);
    final useCustomStyle = config.bgMode != WidgetBgMode.theme ||
        config.opacity < 100 ||
        config.textTone != WidgetTextTone.auto;

    final radius = isLumi ? 24.0 : 20.0;

    final Color accent;
    if (isProj) {
      accent = isDark ? const Color(0xFF7DD3FC) : const Color(0xFF0284C7);
    } else if (isLumi) {
      accent = isDark ? const Color(0xFFFF75A9) : const Color(0xFFFF4B8E);
    } else {
      accent = isDark ? const Color(0xFFD4A459) : const Color(0xFFA9782E);
    }

    Color textPrimary;
    Color textSecondary;
    Color subtleBg;
    Color dividerColor;
    Color trackBg;
    Color todayText;

    if (useCustomStyle) {
      if (useLightText) {
        textPrimary = Colors.white;
        textSecondary = Colors.white.withValues(alpha: 0.82);
        subtleBg = Colors.white.withValues(alpha: config.opacity == 0 ? 0.16 : 0.13);
        dividerColor = Colors.white.withValues(alpha: 0.24);
        trackBg = Colors.white.withValues(alpha: 0.22);
        todayText = isProj
            ? const Color(0xFFBAE6FD)
            : (isLumi ? const Color(0xFFFFA8C8) : const Color(0xFFF6D08A));
      } else {
        textPrimary = const Color(0xFF181816);
        textSecondary = const Color(0xFF4A4640);
        subtleBg = config.opacity == 0
            ? Colors.white.withValues(alpha: 0.50)
            : const Color(0xFF181816).withValues(alpha: 0.07);
        dividerColor = const Color(0xFF181816).withValues(alpha: 0.14);
        trackBg = const Color(0xFF181816).withValues(alpha: 0.14);
        todayText = isProj
            ? const Color(0xFF0369A1)
            : (isLumi ? const Color(0xFFBE185D) : const Color(0xFF8A5A12));
      }
    } else if (isProj) {
      textPrimary = isDark ? Colors.white : const Color(0xFF0C3559);
      textSecondary =
          isDark ? const Color(0xFFC3DDF5) : const Color(0xFF2E5B80);
      subtleBg = isDark
          ? const Color(0x247DD3FC)
          : Colors.white.withValues(alpha: 0.86);
      dividerColor = isDark
          ? const Color(0x4D7DD3FC)
          : const Color(0xFFBAE6FD);
      trackBg = isDark
          ? const Color(0x38BBD7F0)
          : const Color(0xFFCBE7FA);
      todayText =
          isDark ? const Color(0xFFBAE6FD) : const Color(0xFF0369A1);
    } else if (isLumi) {
      textPrimary =
          isDark ? const Color(0xFFFFF5F8) : const Color(0xFF332B32);
      textSecondary =
          isDark ? const Color(0xFFDECFE8) : const Color(0xFF66575E);
      subtleBg = isDark
          ? Colors.white.withValues(alpha: 0.08)
          : Colors.white.withValues(alpha: 0.86);
      dividerColor =
          isDark ? const Color(0xFF573B70) : const Color(0xFFF5C4D8);
      trackBg =
          isDark ? const Color(0xFF3D2A4E) : const Color(0xFFF9D5E5);
      todayText =
          isDark ? const Color(0xFFFFA8C8) : const Color(0xFF9D174D);
    } else {
      textPrimary =
          isDark ? const Color(0xFFF5F0E6) : const Color(0xFF181816);
      textSecondary =
          isDark ? const Color(0xFFD5D2C8) : const Color(0xFF554F44);
      subtleBg = isDark ? const Color(0xFF272D34) : const Color(0xFFEFE5D4);
      dividerColor =
          isDark ? const Color(0xFF3E4650) : const Color(0xFFDECBB0);
      trackBg = isDark ? const Color(0xFF2E343C) : const Color(0xFFE5DAC7);
      todayText =
          isDark ? const Color(0xFFEAC381) : const Color(0xFF7C5418);
    }

    final Color statusColor;
    final Color statusBg;
    final List<Color> progressGradient;
    switch (snapshot.health) {
      case WidgetBudgetHealth.normal:
        statusColor = useLightText
            ? const Color(0xFF6EE7B7)
            : const Color(0xFF157A49);
        statusBg = useLightText
            ? const Color(0xFF16352B)
            : const Color(0xFFE6FAEE);
        progressGradient = isProj
            ? (isDark
                ? const [Color(0xFF38BDF8), Color(0xFF7DD3FC)]
                : const [Color(0xFF0284C7), Color(0xFF38BDF8)])
            : (isLumi
                ? (isDark
                    ? const [Color(0xFFFF6BA3), Color(0xFFFFA3C6)]
                    : const [Color(0xFFFF5B9A), Color(0xFFFF8AB8)])
                : (isDark
                    ? const [Color(0xFFC99A52), Color(0xFFEAC381)]
                    : const [Color(0xFFA9782E), Color(0xFFD4A153)]));
        break;
      case WidgetBudgetHealth.warning:
        statusColor = useLightText
            ? const Color(0xFFFBBF24)
            : const Color(0xFFB45309);
        statusBg = useLightText
            ? const Color(0xFF3B2814)
            : const Color(0xFFFEF3C7);
        progressGradient = const [Color(0xFFF59E0B), Color(0xFFFB923C)];
        todayText = statusColor;
        break;
      case WidgetBudgetHealth.over:
        statusColor = useLightText
            ? const Color(0xFFFF6E82)
            : const Color(0xFFE11D48);
        statusBg = useLightText
            ? const Color(0xFF451A28)
            : const Color(0xFFFFE4E9);
        progressGradient = const [Color(0xFFE64A63), Color(0xFFFF6B81)];
        todayText = statusColor;
        break;
    }

    // Background decoration
    Gradient? bgGradient;
    Color? bgColor;
    Color borderColor;
    List<BoxShadow>? shadows;

    if (config.opacity == 0) {
      bgColor = Colors.transparent;
      borderColor = Colors.transparent;
      shadows = null;
    } else if (config.bgMode == WidgetBgMode.theme && config.opacity == 100) {
      final List<Color> gradColors;
      if (isProj) {
        gradColors = isDark
            ? const [Color(0xFF0D2E52), Color(0xFF164475)]
            : const [Color(0xFFCBEBFF), Color(0xFFEFF9FF), Color(0xFFFFF9E8)];
        borderColor =
            isDark ? const Color(0x7338BDF8) : const Color(0xFF7DD3FC);
      } else if (isLumi) {
        gradColors = isDark
            ? const [Color(0xFF2A1B36), Color(0xFF20152D), Color(0xFF2E1A30)]
            : const [Color(0xFFFFFDF8), Color(0xFFFFEBF3), Color(0xFFFFF4D6)];
        borderColor =
            isDark ? const Color(0xFF4A335E) : const Color(0xFFF8C6DC);
      } else {
        gradColors = isDark
            ? const [Color(0xFF1E2328), Color(0xFF171B1F)]
            : const [Color(0xFFFFFDF9), Color(0xFFF7EFE1)];
        borderColor =
            isDark ? const Color(0xFF343B43) : const Color(0xFFE4D5BC);
      }
      bgGradient = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: gradColors,
      );
      shadows = [
        BoxShadow(
          color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.10),
          blurRadius: 16,
          offset: const Offset(0, 6),
        ),
      ];
    } else {
      final Color solidBase;
      if (config.bgMode == WidgetBgMode.custom) {
        solidBase = WidgetConfig.parseColor(config.customColorHex);
      } else if (isProj) {
        solidBase =
            isDark ? const Color(0xFF113862) : const Color(0xFFDCF1FF);
      } else if (isLumi) {
        solidBase =
            isDark ? const Color(0xFF251830) : const Color(0xFFFFEBF3);
      } else {
        solidBase =
            isDark ? const Color(0xFF1B2025) : const Color(0xFFF9F3E8);
      }
      bgColor = solidBase.withValues(alpha: alpha);
      borderColor = useLightText
          ? Colors.white.withValues(alpha: (alpha * 0.45 + 0.08).clamp(0, 0.30))
          : const Color(0xFF181816)
              .withValues(alpha: (alpha * 0.25 + 0.05).clamp(0, 0.18));
      shadows = alpha >= 0.5
          ? [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.10),
                blurRadius: 14,
                offset: const Offset(0, 5),
              ),
            ]
          : null;
    }

    final textShadows = (config.opacity < 45 && useLightText)
        ? [
            Shadow(
              color: Colors.black.withValues(alpha: 0.60),
              blurRadius: 4,
              offset: const Offset(0, 1),
            ),
          ]
        : null;

    Widget content;
    switch (size) {
      case _PreviewWidgetSize.w4x2:
        content = _build4x2Content(
          textPrimary: textPrimary,
          textSecondary: textSecondary,
          subtleBg: subtleBg,
          dividerColor: dividerColor,
          trackBg: trackBg,
          accent: accent,
          todayText: todayText,
          statusColor: statusColor,
          statusBg: statusBg,
          progressGradient: progressGradient,
          textShadows: textShadows,
        );
        break;
      case _PreviewWidgetSize.w2x2:
        content = _build2x2Content(
          textPrimary: textPrimary,
          textSecondary: textSecondary,
          subtleBg: subtleBg,
          trackBg: trackBg,
          accent: accent,
          todayText: todayText,
          progressGradient: progressGradient,
          textShadows: textShadows,
        );
        break;
      case _PreviewWidgetSize.w4x1:
        content = _build4x1Content(
          textPrimary: textPrimary,
          textSecondary: textSecondary,
          dividerColor: dividerColor,
          trackBg: trackBg,
          barColor: snapshot.health == WidgetBudgetHealth.normal
              ? accent
              : statusColor,
          todayText: todayText,
          progressGradient: progressGradient,
          textShadows: textShadows,
        );
        break;
    }

    final cardBox = Container(
      padding: EdgeInsets.all(size == _PreviewWidgetSize.w4x2 ? 16 : 12),
      decoration: BoxDecoration(
        color: bgColor,
        gradient: bgGradient,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: shadows,
      ),
      child: content,
    );

    if (config.opacity > 0 && config.opacity < 85) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: cardBox,
        ),
      );
    }

    return cardBox;
  }

  Widget _build4x2Content({
    required Color textPrimary,
    required Color textSecondary,
    required Color subtleBg,
    required Color dividerColor,
    required Color trackBg,
    required Color accent,
    required Color todayText,
    required Color statusColor,
    required Color statusBg,
    required List<Color> progressGradient,
    required List<Shadow>? textShadows,
  }) {
    final rec1 = snapshot.recentItems.isNotEmpty ? snapshot.recentItems[0] : null;
    final rec2 = snapshot.recentItems.length > 1 ? snapshot.recentItems[1] : null;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Top row
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: subtleBg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        snapshot.headerBadgeText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: VaultTheme.fontFamily,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: snapshot.isSpecialProject
                              ? textPrimary
                              : accent,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: statusBg,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                snapshot.statusPillText,
                style: VaultTheme.tabular(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: statusColor,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Middle: Today Spent (left) | Hairline divider | Recent 2 (right)
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                flex: 5,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      snapshot.todayLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: todayText,
                        shadows: textShadows,
                      ),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        snapshot.todayAmountText,
                        style: VaultTheme.tabular(
                          fontSize: 30,
                          fontWeight: FontWeight.w800,
                          color: todayText,
                        ).copyWith(shadows: textShadows),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 1,
                margin: const EdgeInsets.symmetric(horizontal: 12),
                color: dividerColor,
              ),
              Expanded(
                flex: 7,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      snapshot.recentSectionTitle,
                      style: TextStyle(
                        fontFamily: VaultTheme.fontFamily,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: textSecondary,
                        shadows: textShadows,
                      ),
                    ),
                    const SizedBox(height: 4),
                    _buildRecentRow(
                      title: rec1?.title ?? (snapshot.isThai ? 'ยังไม่มีรายการ' : 'No items yet'),
                      amount: rec1?.amountText ?? '—',
                      textColor: textPrimary,
                      shadows: textShadows,
                    ),
                    if (rec2 != null) ...[
                      const SizedBox(height: 3),
                      _buildRecentRow(
                        title: rec2.title,
                        amount: rec2.amountText,
                        textColor: textPrimary,
                        shadows: textShadows,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(height: 1, color: dividerColor),
        const SizedBox(height: 10),

        // Bottom Spent / Budget + Progress + Subtle Remaining
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              snapshot.spentBudgetLabel,
              style: TextStyle(
                fontFamily: VaultTheme.fontFamily,
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: textSecondary,
                shadows: textShadows,
              ),
            ),
            Text(
              '${snapshot.percentUsed}%',
              style: VaultTheme.tabular(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: textSecondary,
              ).copyWith(shadows: textShadows),
            ),
          ],
        ),
        const SizedBox(height: 6),
        _buildProgressBar(
          percent: snapshot.percentUsed,
          trackBg: trackBg,
          gradientColors: progressGradient,
          height: 9,
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  snapshot.spentBudgetText,
                  style: VaultTheme.tabular(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: textPrimary,
                  ).copyWith(shadows: textShadows),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              snapshot.remainingSubtleText,
              style: VaultTheme.tabular(
                fontSize: 12,
                fontWeight: FontWeight.w400,
                color: textSecondary,
              ).copyWith(shadows: textShadows),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildRecentRow({
    required String title,
    required String amount,
    required Color textColor,
    required List<Shadow>? shadows,
  }) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: VaultTheme.fontFamily,
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: textColor,
              shadows: shadows,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          amount,
          style: VaultTheme.tabular(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: textColor,
          ).copyWith(shadows: shadows),
        ),
      ],
    );
  }

  Widget _build2x2Content({
    required Color textPrimary,
    required Color textSecondary,
    required Color subtleBg,
    required Color trackBg,
    required Color accent,
    required Color todayText,
    required List<Color> progressGradient,
    required List<Shadow>? textShadows,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(
              color: subtleBg,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              snapshot.compactMonthText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: VaultTheme.fontFamily,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: snapshot.isSpecialProject ? textPrimary : accent,
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          snapshot.todayLabel,
          style: TextStyle(
            fontFamily: VaultTheme.fontFamily,
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: todayText,
            shadows: textShadows,
          ),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            snapshot.todayAmountText,
            style: VaultTheme.tabular(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              color: todayText,
            ).copyWith(shadows: textShadows),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              snapshot.isThai ? 'ใช้ไป / งบ' : 'Spent / Budget',
              style: TextStyle(
                fontFamily: VaultTheme.fontFamily,
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: textSecondary,
                shadows: textShadows,
              ),
            ),
            Text(
              '${snapshot.percentUsed}%',
              style: VaultTheme.tabular(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: textSecondary,
              ).copyWith(shadows: textShadows),
            ),
          ],
        ),
        const SizedBox(height: 4),
        _buildProgressBar(
          percent: snapshot.percentUsed,
          trackBg: trackBg,
          gradientColors: progressGradient,
          height: 8,
        ),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            snapshot.spentBudgetText,
            style: VaultTheme.tabular(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: textPrimary,
            ).copyWith(shadows: textShadows),
          ),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            snapshot.remainingSubtleText,
            style: VaultTheme.tabular(
              fontSize: 11.5,
              fontWeight: FontWeight.w400,
              color: textSecondary,
            ).copyWith(shadows: textShadows),
          ),
        ),
      ],
    );
  }

  Widget _build4x1Content({
    required Color textPrimary,
    required Color textSecondary,
    required Color dividerColor,
    required Color trackBg,
    required Color barColor,
    required Color todayText,
    required List<Color> progressGradient,
    required List<Shadow>? textShadows,
  }) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 5,
            height: 40,
            decoration: BoxDecoration(
              color: barColor,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          const SizedBox(width: 9),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                snapshot.todayLabel,
                style: TextStyle(
                  fontFamily: VaultTheme.fontFamily,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: todayText,
                  shadows: textShadows,
                ),
              ),
              Text(
                snapshot.todayAmountText,
                style: VaultTheme.tabular(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: todayText,
                ).copyWith(shadows: textShadows),
              ),
            ],
          ),
          Container(
            width: 1,
            margin: const EdgeInsets.symmetric(horizontal: 12),
            color: dividerColor,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          snapshot.spentBudgetText,
                          style: VaultTheme.tabular(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: textPrimary,
                          ).copyWith(shadows: textShadows),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${snapshot.percentUsed}%',
                      style: VaultTheme.tabular(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: textSecondary,
                      ).copyWith(shadows: textShadows),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                _buildProgressBar(
                  percent: snapshot.percentUsed,
                  trackBg: trackBg,
                  gradientColors: progressGradient,
                  height: 6,
                ),
                const SizedBox(height: 4),
                Text(
                  snapshot.remainingSubtleText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: VaultTheme.tabular(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w400,
                    color: textSecondary,
                  ).copyWith(shadows: textShadows),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProgressBar({
    required int percent,
    required Color trackBg,
    required List<Color> gradientColors,
    required double height,
  }) {
    final fraction = (percent.clamp(0, 100)) / 100.0;
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: Container(
        height: height,
        color: trackBg,
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: fraction,
          child: Container(
            height: height,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              gradient: LinearGradient(colors: gradientColors),
            ),
          ),
        ),
      ),
    );
  }
}
