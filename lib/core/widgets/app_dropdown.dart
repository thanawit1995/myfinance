import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme/vault_theme.dart';

class _SelectedDropdownValue<T> {
  final T? value;
  const _SelectedDropdownValue(this.value);
}

/// Rounded, animated pop-out dropdown button matching VAULT & Lumi themes.
class AppDropdownButton<T> extends StatefulWidget {
  final T? value;
  final List<DropdownMenuItem<T>>? items;
  final ValueChanged<T?>? onChanged;
  final Widget? hint;
  final Widget? disabledHint;
  final DropdownButtonBuilder? selectedItemBuilder;
  final bool isExpanded;
  final bool isDense;
  final TextStyle? style;
  final Color? dropdownColor;
  final Widget? icon;
  final double iconSize;
  final double? menuMaxHeight;
  final BorderRadius? borderRadius;
  final Widget? underline;
  final int elevation;
  final EdgeInsetsGeometry? padding;
  final AlignmentGeometry alignment;
  final bool _insideInputDecorator;

  const AppDropdownButton({
    super.key,
    this.value,
    required this.items,
    required this.onChanged,
    this.hint,
    this.disabledHint,
    this.selectedItemBuilder,
    this.isExpanded = false,
    this.isDense = false,
    this.style,
    this.dropdownColor,
    this.icon,
    this.iconSize = 22.0,
    this.menuMaxHeight,
    this.borderRadius,
    this.underline,
    this.elevation = 8,
    this.padding,
    this.alignment = AlignmentDirectional.centerStart,
  }) : _insideInputDecorator = false;

  const AppDropdownButton._forFormField({
    super.key,
    this.value,
    required this.items,
    required this.onChanged,
    this.hint,
    this.disabledHint,
    this.selectedItemBuilder,
    this.isExpanded = true,
    this.isDense = false,
    this.style,
    this.dropdownColor,
    this.icon,
    this.iconSize = 22.0,
    this.menuMaxHeight,
    this.borderRadius,
    this.padding,
    this.alignment = AlignmentDirectional.centerStart,
  })  : underline = const SizedBox.shrink(),
        elevation = 8,
        _insideInputDecorator = true;

  @override
  State<AppDropdownButton<T>> createState() => _AppDropdownButtonState<T>();
}

class _AppDropdownButtonState<T> extends State<AppDropdownButton<T>> {
  final GlobalKey _anchorKey = GlobalKey();
  bool _isMenuOpen = false;

  bool get _isEnabled => widget.onChanged != null && (widget.items?.isNotEmpty ?? false);

  Future<void> _openMenu() async {
    if (!_isEnabled) return;
    final items = widget.items;
    if (items == null || items.isEmpty) return;

    final renderObj = _anchorKey.currentContext?.findRenderObject();
    if (renderObj is! RenderBox || !renderObj.hasSize) return;

    final overlayBox = Navigator.of(context).overlay?.context.findRenderObject() as RenderBox?;
    final topLeft = renderObj.localToGlobal(Offset.zero, ancestor: overlayBox);
    final anchorRect = topLeft & renderObj.size;

    setState(() => _isMenuOpen = true);

    final result = await Navigator.of(context).push<_SelectedDropdownValue<T>>(
      _PopDropdownRoute<T>(
        anchorRect: anchorRect,
        items: items,
        selectedValue: widget.value,
        dropdownColor: widget.dropdownColor,
        textStyle: widget.style,
        menuMaxHeight: widget.menuMaxHeight,
        borderRadius: widget.borderRadius,
      ),
    );

    if (mounted) {
      setState(() => _isMenuOpen = false);
      if (result != null) {
        widget.onChanged?.call(result.value);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items ?? const [];
    final isDark = VaultTheme.isDark(context);
    final accent = VaultTheme.accent(context);
    final effectiveStyle = (widget.style ??
            TextStyle(
              fontFamily: VaultTheme.fontFamily,
              fontSize: 14,
              color: VaultTheme.primaryText(context),
            ))
        .copyWith(
      color: _isEnabled
          ? (widget.style?.color ?? VaultTheme.primaryText(context))
          : VaultTheme.mutedText(context),
    );

    int selectedIndex = -1;
    for (int i = 0; i < items.length; i++) {
      if (items[i].value == widget.value) {
        selectedIndex = i;
        break;
      }
    }

    Widget? displayContent;
    if (selectedIndex >= 0) {
      if (widget.selectedItemBuilder != null) {
        final built = widget.selectedItemBuilder!(context);
        if (selectedIndex < built.length) {
          displayContent = built[selectedIndex];
        }
      }
      displayContent ??= items[selectedIndex].child;
    } else if (!_isEnabled && widget.disabledHint != null) {
      displayContent = widget.disabledHint;
    } else if (widget.hint != null) {
      displayContent = DefaultTextStyle(
        style: effectiveStyle.copyWith(color: VaultTheme.mutedText(context)),
        child: widget.hint!,
      );
    } else {
      displayContent = const SizedBox.shrink();
    }

    final wrappedDisplay = DefaultTextStyle.merge(
      style: effectiveStyle,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      child: Align(
        alignment: widget.alignment,
        widthFactor: widget.isExpanded ? null : 1.0,
        heightFactor: 1.0,
        child: displayContent,
      ),
    );

    final chevron = AnimatedRotation(
      turns: _isMenuOpen ? 0.5 : 0.0,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      child: widget.icon ??
          Icon(
            Icons.keyboard_arrow_down_rounded,
            size: widget.iconSize,
            color: _isMenuOpen
                ? accent
                : (_isEnabled
                    ? VaultTheme.secondaryText(context)
                    : VaultTheme.mutedText(context).withValues(alpha: isDark ? 0.5 : 0.6)),
          ),
    );

    final EdgeInsetsGeometry resolvedPadding = widget.padding ??
        (widget._insideInputDecorator
            ? EdgeInsets.zero
            : EdgeInsets.symmetric(
                horizontal: widget.isDense ? 2 : 4,
                vertical: widget.isDense ? 2 : 6,
              ));

    return InkWell(
      key: _anchorKey,
      borderRadius: widget.borderRadius ?? BorderRadius.circular(10),
      onTap: _isEnabled ? _openMenu : null,
      child: Padding(
        padding: resolvedPadding,
        child: Row(
          mainAxisSize: widget.isExpanded ? MainAxisSize.max : MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (widget.isExpanded)
              Expanded(child: wrappedDisplay)
            else
              Flexible(child: wrappedDisplay),
            const SizedBox(width: 4),
            chevron,
          ],
        ),
      ),
    );
  }
}

/// FormField drop-in replacement for [DropdownButtonFormField] with pop-out
/// animation and rounded corners across VAULT & Lumi themes.
class AppDropdownFormField<T> extends FormField<T> {
  final T? value;
  final List<DropdownMenuItem<T>>? items;
  final ValueChanged<T?>? onChanged;
  final InputDecoration decoration;
  final Widget? hint;
  final Widget? disabledHint;
  final DropdownButtonBuilder? selectedItemBuilder;
  final bool isExpanded;
  final bool isDense;
  final TextStyle? style;
  final Color? dropdownColor;
  final Widget? icon;
  final double iconSize;
  final double? menuMaxHeight;
  final BorderRadius? borderRadius;
  final AlignmentGeometry alignment;

  AppDropdownFormField({
    super.key,
    this.value,
    T? initialValue,
    required this.items,
    required this.onChanged,
    this.decoration = const InputDecoration(),
    super.validator,
    super.onSaved,
    super.autovalidateMode,
    this.hint,
    this.disabledHint,
    this.selectedItemBuilder,
    this.isExpanded = true,
    this.isDense = false,
    this.style,
    this.dropdownColor,
    this.icon,
    this.iconSize = 22.0,
    this.menuMaxHeight,
    this.borderRadius,
    this.alignment = AlignmentDirectional.centerStart,
  }) : super(
          initialValue: value ?? initialValue,
          enabled: onChanged != null,
          builder: (FormFieldState<T> field) {
            final state = field as _AppDropdownFormFieldState<T>;
            final effectiveDecoration = decoration
                .applyDefaults(Theme.of(field.context).inputDecorationTheme)
                .copyWith(errorText: field.errorText);

            final effectiveValue = state.value;
            final hasMatchingItem =
                items != null && items.any((item) => item.value == effectiveValue);

            return InputDecorator(
              decoration: effectiveDecoration,
              isEmpty: !hasMatchingItem && hint == null,
              child: AppDropdownButton<T>._forFormField(
                value: hasMatchingItem ? effectiveValue : null,
                items: items,
                onChanged: onChanged == null
                    ? null
                    : (T? newVal) {
                        field.didChange(newVal);
                        onChanged(newVal);
                      },
                hint: hint,
                disabledHint: disabledHint,
                selectedItemBuilder: selectedItemBuilder,
                isExpanded: isExpanded,
                isDense: isDense,
                style: style,
                dropdownColor: dropdownColor,
                icon: icon,
                iconSize: iconSize,
                menuMaxHeight: menuMaxHeight,
                borderRadius: borderRadius,
                alignment: alignment,
              ),
            );
          },
        );

  @override
  FormFieldState<T> createState() => _AppDropdownFormFieldState<T>();
}

class _AppDropdownFormFieldState<T> extends FormFieldState<T> {
  @override
  AppDropdownFormField<T> get widget => super.widget as AppDropdownFormField<T>;

  @override
  void didUpdateWidget(covariant AppDropdownFormField<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldTarget = oldWidget.value ?? oldWidget.initialValue;
    final newTarget = widget.value ?? widget.initialValue;
    if (oldTarget != newTarget && value != newTarget) {
      setValue(newTarget);
    }
  }
}

class _PopDropdownRoute<T> extends PopupRoute<_SelectedDropdownValue<T>> {
  final Rect anchorRect;
  final List<DropdownMenuItem<T>> items;
  final T? selectedValue;
  final Color? dropdownColor;
  final TextStyle? textStyle;
  final double? menuMaxHeight;
  final BorderRadius? borderRadius;

  _PopDropdownRoute({
    required this.anchorRect,
    required this.items,
    required this.selectedValue,
    this.dropdownColor,
    this.textStyle,
    this.menuMaxHeight,
    this.borderRadius,
  });

  @override
  Color? get barrierColor => Colors.black.withValues(alpha: 0.08);

  @override
  bool get barrierDismissible => true;

  @override
  String? get barrierLabel => 'Dismiss dropdown';

  @override
  Duration get transitionDuration => const Duration(milliseconds: 220);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 150);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final media = MediaQuery.of(context);
    final isLumi = VaultTheme.isLumi(context);
    final isDark = VaultTheme.isDark(context);
    final accent = VaultTheme.accent(context);
    final bg = dropdownColor ?? VaultTheme.surface(context);
    final border = VaultTheme.border(context);
    final radius = borderRadius ?? BorderRadius.circular(isLumi ? 18 : 14);

    final safeTop = media.padding.top + 12;
    final safeBottom = media.padding.bottom + 12;
    final spaceBelow = math.max(0.0, media.size.height - safeBottom - (anchorRect.bottom + 6));
    final spaceAbove = math.max(0.0, (anchorRect.top - 6) - safeTop);
    final estimatedItemHeight = 46.0;
    final estimatedTotalHeight = items.length * estimatedItemHeight + 14.0;
    final openUpward = spaceBelow < math.min(estimatedTotalHeight, 220.0) && spaceAbove > spaceBelow;

    final availableVertical = openUpward ? spaceAbove : spaceBelow;
    final resolvedMaxHeight = math.max(
      120.0,
      math.min(menuMaxHeight ?? 320.0, availableVertical),
    );

    final scaleAnim = Tween<double>(begin: 0.86, end: 1.0).animate(
      CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutBack,
        reverseCurve: Curves.easeInCubic,
      ),
    );
    final fadeAnim = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );

    final baseTextStyle = (textStyle ??
            TextStyle(
              fontFamily: VaultTheme.fontFamily,
              fontSize: 13.5,
              color: VaultTheme.primaryText(context),
            ))
        .copyWith(height: 1.3);

    return SafeArea(
      top: false,
      bottom: false,
      child: CustomSingleChildLayout(
        delegate: _PopDropdownLayoutDelegate(
          anchorRect: anchorRect,
          mediaPadding: media.padding,
          openUpward: openUpward,
          maxHeight: resolvedMaxHeight,
        ),
        child: FadeTransition(
          opacity: fadeAnim,
          child: ScaleTransition(
            scale: scaleAnim,
            alignment: openUpward ? Alignment.bottomCenter : Alignment.topCenter,
            child: Material(
              color: bg,
              elevation: 10,
              shadowColor: Colors.black.withValues(alpha: isDark ? 0.45 : 0.16),
              shape: RoundedRectangleBorder(
                borderRadius: radius,
                side: BorderSide(
                  color: border.withValues(alpha: isDark ? 0.9 : 0.85),
                  width: 0.9,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: resolvedMaxHeight),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final item in items)
                        _buildItemRow(
                          context,
                          item: item,
                          isSelected: item.value == selectedValue,
                          accent: accent,
                          isDark: isDark,
                          baseTextStyle: baseTextStyle,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildItemRow(
    BuildContext context, {
    required DropdownMenuItem<T> item,
    required bool isSelected,
    required Color accent,
    required bool isDark,
    required TextStyle baseTextStyle,
  }) {
    final itemStyle = baseTextStyle.copyWith(
      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
      color: !item.enabled
          ? VaultTheme.mutedText(context)
          : (isSelected ? accent : (baseTextStyle.color ?? VaultTheme.primaryText(context))),
    );

    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: item.enabled
          ? () {
              item.onTap?.call();
              Navigator.of(context).pop(_SelectedDropdownValue<T>(item.value));
            }
          : null,
      child: Container(
        constraints: const BoxConstraints(minHeight: 42),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: isSelected
              ? accent.withValues(alpha: isDark ? 0.18 : 0.10)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Expanded(
              child: DefaultTextStyle.merge(
                style: itemStyle,
                child: item.child,
              ),
            ),
            if (isSelected) ...[
              const SizedBox(width: 8),
              Icon(Icons.check_rounded, size: 17, color: accent),
            ],
          ],
        ),
      ),
    );
  }
}

class _PopDropdownLayoutDelegate extends SingleChildLayoutDelegate {
  final Rect anchorRect;
  final EdgeInsets mediaPadding;
  final bool openUpward;
  final double maxHeight;

  _PopDropdownLayoutDelegate({
    required this.anchorRect,
    required this.mediaPadding,
    required this.openUpward,
    required this.maxHeight,
  });

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final safeW = math.max(160.0, constraints.maxWidth - mediaPadding.horizontal - 24.0);
    final preferredMinW = math.min(safeW, math.max(anchorRect.width, 168.0));
    return BoxConstraints(
      minWidth: preferredMinW,
      maxWidth: safeW,
      maxHeight: maxHeight,
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final minX = mediaPadding.left + 12.0;
    final maxX = math.max(minX, size.width - mediaPadding.right - 12.0 - childSize.width);
    final dx = anchorRect.left.clamp(minX, maxX);

    final minY = mediaPadding.top + 12.0;
    final maxY = math.max(minY, size.height - mediaPadding.bottom - 12.0 - childSize.height);
    final rawY = openUpward ? (anchorRect.top - 6.0 - childSize.height) : (anchorRect.bottom + 6.0);
    final dy = rawY.clamp(minY, maxY);

    return Offset(dx, dy);
  }

  @override
  bool shouldRelayout(covariant _PopDropdownLayoutDelegate oldDelegate) {
    return anchorRect != oldDelegate.anchorRect ||
        openUpward != oldDelegate.openUpward ||
        maxHeight != oldDelegate.maxHeight ||
        mediaPadding != oldDelegate.mediaPadding;
  }
}
