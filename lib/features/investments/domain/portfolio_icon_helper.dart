import 'package:flutter/material.dart';
import '../../../../core/widgets/category_icon_helper.dart';

/// Encodes and renders custom portfolio icons stored inside the existing
/// `investment_portfolios.color` column (e.g. `'icon:bank:dime'`) so cloud sync
/// and Time Machine work immediately without any DB schema changes.
class PortfolioIconHelper {
  static const String iconPrefix = 'icon:';

  static String? extractIconKey(String? rawColorField) {
    if (rawColorField == null || !rawColorField.startsWith(iconPrefix)) {
      return null;
    }
    final key = rawColorField.substring(iconPrefix.length).trim();
    return key.isEmpty ? null : key;
  }

  static String? encodeIconKey(String? iconKey) {
    if (iconKey == null || iconKey.trim().isEmpty) return null;
    return '$iconPrefix${iconKey.trim()}';
  }

  static Widget buildPortfolioIcon(
    String? rawColorField, {
    double size = 22,
    Color? fallbackColor,
  }) {
    final iconKey = extractIconKey(rawColorField);
    if (iconKey != null) {
      return CategoryIconHelper.buildIconWidget(
        iconKey,
        size: size,
        color: fallbackColor,
      );
    }
    return Icon(
      Icons.folder_special_rounded,
      size: size,
      color: fallbackColor,
    );
  }
}
