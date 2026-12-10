import 'package:flutter/material.dart';
import '../theme/vault_theme.dart';

/// Opens a responsive form modal: full-width bottom sheet on mobile (< 600px)
/// and a centered dialog on PC/Tablet (>= 600px).
Future<T?> showAdaptiveFormModal<T>({
  required BuildContext context,
  required Widget Function(BuildContext context, bool isBottomSheet) builder,
  bool barrierDismissible = true,
}) {
  final screenWidth = MediaQuery.sizeOf(context).width;
  if (screenWidth < 600) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      isDismissible: barrierDismissible,
      enableDrag: barrierDismissible,
      backgroundColor: Colors.transparent,
      builder: (ctx) => builder(ctx, true),
    );
  }
  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    builder: (ctx) => builder(ctx, false),
  );
}

/// Standardized shell for Add/Edit forms across VAULT and Lumi (Light & Dark).
class AdaptiveFormModalShell extends StatelessWidget {
  final bool isBottomSheet;
  final String title;
  final String? subtitle;
  final IconData? leadingIcon;
  final Color? accentColor;
  final Widget? titleTrailing;
  final Widget body;
  final Widget? footer;
  final double maxDialogWidth;
  final double maxHeightFraction;
  final EdgeInsetsGeometry bodyPadding;

  const AdaptiveFormModalShell({
    super.key,
    required this.isBottomSheet,
    required this.title,
    this.subtitle,
    this.leadingIcon,
    this.accentColor,
    this.titleTrailing,
    required this.body,
    this.footer,
    this.maxDialogWidth = 540,
    this.maxHeightFraction = 0.90,
    this.bodyPadding = const EdgeInsets.fromLTRB(18, 14, 18, 14),
  });

  /// Theme-aware input decoration for form fields inside adaptive modals.
  static InputDecoration inputDecoration(
    BuildContext context, {
    required String labelText,
    String? hintText,
    String? helperText,
    String? prefixText,
    String? suffixText,
    Widget? prefixIcon,
    Widget? suffixIcon,
  }) {
    final isDark = VaultTheme.isDark(context);
    final border = VaultTheme.border(context);
    final accent = VaultTheme.accent(context);
    final secondaryText = VaultTheme.secondaryText(context);

    return InputDecoration(
      labelText: labelText,
      hintText: hintText,
      helperText: helperText,
      prefixText: prefixText,
      suffixText: suffixText,
      prefixIcon: prefixIcon,
      suffixIcon: suffixIcon,
      isDense: true,
      labelStyle: TextStyle(
        fontFamily: VaultTheme.fontFamily,
        fontSize: 13,
        color: secondaryText,
      ),
      hintStyle: TextStyle(
        fontFamily: VaultTheme.fontFamily,
        fontSize: 12.5,
        color: VaultTheme.mutedText(context),
      ),
      helperStyle: TextStyle(
        fontFamily: VaultTheme.fontFamily,
        fontSize: 11,
        color: secondaryText,
      ),
      filled: true,
      fillColor: VaultTheme.surfaceSubtle(context).withValues(alpha: isDark ? 0.50 : 0.45),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: border.withValues(alpha: 0.75), width: 0.8),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: border.withValues(alpha: 0.75), width: 0.8),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: accent, width: 1.4),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: VaultTheme.negative(context), width: 1.0),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: VaultTheme.negative(context), width: 1.4),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = VaultTheme.isDark(context);
    final surface = VaultTheme.surface(context);
    final border = VaultTheme.border(context);
    final primaryText = VaultTheme.primaryText(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final accent = accentColor ?? VaultTheme.accent(context);
    final screenHeight = MediaQuery.sizeOf(context).height;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    final header = Padding(
      padding: EdgeInsets.fromLTRB(18, isBottomSheet ? 10 : 16, 10, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (leadingIcon != null) ...[
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: isDark ? 0.22 : 0.13),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(leadingIcon, size: 19, color: accent),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: primaryText,
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 1),
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: VaultTheme.fontFamily,
                      fontSize: 11.5,
                      color: secondaryText,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (titleTrailing != null) ...[
            const SizedBox(width: 6),
            titleTrailing!,
          ],
          IconButton(
            icon: Icon(Icons.close_rounded, size: 20, color: secondaryText),
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.all(4),
            constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ],
      ),
    );

    final hairline = Divider(
      height: 1,
      thickness: 0.7,
      color: border.withValues(alpha: isDark ? 0.55 : 0.7),
    );

    final innerContent = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isBottomSheet)
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 2),
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: secondaryText.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
        header,
        hairline,
        Flexible(
          child: SingleChildScrollView(
            padding: bodyPadding,
            child: body,
          ),
        ),
        if (footer != null) ...[
          hairline,
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
              child: footer!,
            ),
          ),
        ],
      ],
    );

    if (isBottomSheet) {
      return Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: screenHeight * maxHeightFraction),
          child: Material(
            color: surface,
            shape: RoundedRectangleBorder(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
              side: BorderSide(color: border.withValues(alpha: 0.7), width: 0.8),
            ),
            clipBehavior: Clip.antiAlias,
            child: innerContent,
          ),
        ),
      );
    }

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: maxDialogWidth,
          maxHeight: screenHeight * maxHeightFraction,
        ),
        child: Material(
          color: surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: border.withValues(alpha: 0.75), width: 0.8),
          ),
          clipBehavior: Clip.antiAlias,
          child: innerContent,
        ),
      ),
    );
  }
}

/// Responsive pinned footer for Add/Edit modals with Cancel, Submit, and optional leading action.
class AdaptiveFormFooter extends StatelessWidget {
  final String cancelLabel;
  final String submitLabel;
  final VoidCallback? onCancel;
  final VoidCallback? onSubmit;
  final bool isSaving;
  final Color? submitColor;
  final Widget? leadingAction;

  const AdaptiveFormFooter({
    super.key,
    required this.cancelLabel,
    required this.submitLabel,
    required this.onCancel,
    required this.onSubmit,
    this.isSaving = false,
    this.submitColor,
    this.leadingAction,
  });

  @override
  Widget build(BuildContext context) {
    final accent = submitColor ?? VaultTheme.accent(context);
    final secondaryText = VaultTheme.secondaryText(context);
    final isDark = VaultTheme.isDark(context);

    final cancelBtn = TextButton(
      onPressed: isSaving ? null : onCancel,
      style: TextButton.styleFrom(
        foregroundColor: secondaryText,
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 12),
      ),
      child: Text(
        cancelLabel,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontFamily: VaultTheme.fontFamily,
          fontSize: 13.5,
        ),
      ),
    );

    final submitBtn = Flexible(
      child: FilledButton(
        onPressed: isSaving ? null : onSubmit,
        style: FilledButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: isDark && !VaultTheme.isLumi(context) ? Colors.black : Colors.white,
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        child: isSaving
            ? SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: isDark && !VaultTheme.isLumi(context) ? Colors.black : Colors.white,
                ),
              )
            : FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  submitLabel,
                  maxLines: 1,
                  style: const TextStyle(
                    fontFamily: VaultTheme.fontFamily,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
      ),
    );

    if (leadingAction != null) {
      return Row(
        children: [
          leadingAction!,
          const SizedBox(width: 8),
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                cancelBtn,
                const SizedBox(width: 6),
                submitBtn,
              ],
            ),
          ),
        ],
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        cancelBtn,
        const SizedBox(width: 8),
        submitBtn,
      ],
    );
  }
}
