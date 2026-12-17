import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Background style selected by the user for Android Home Screen widgets.
enum WidgetBgMode {
  theme,
  transparent,
  glass,
  custom;

  static WidgetBgMode fromStorage(String? raw) {
    return WidgetBgMode.values.firstWhere(
      (e) => e.name == raw,
      orElse: () => WidgetBgMode.theme,
    );
  }
}

/// Text contrast mode for Android Home Screen widgets.
enum WidgetTextTone {
  auto,
  dark,
  light;

  static WidgetTextTone fromStorage(String? raw) {
    return WidgetTextTone.values.firstWhere(
      (e) => e.name == raw,
      orElse: () => WidgetTextTone.auto,
    );
  }
}

/// User-customizable appearance preferences for Android Home Screen widgets.
class WidgetConfig {
  static const List<String> presetColors = [
    '#FFEBF3',
    '#FFF6E5',
    '#DCF1FF',
    '#E6FAF0',
    '#F3ECFF',
    '#FFFFFF',
    '#1A1E21',
    '#22162E',
  ];

  final WidgetBgMode bgMode;
  final String customColorHex;
  final int opacity;
  final WidgetTextTone textTone;

  const WidgetConfig({
    this.bgMode = WidgetBgMode.theme,
    this.customColorHex = '#FFEBF3',
    this.opacity = 100,
    this.textTone = WidgetTextTone.auto,
  });

  /// Normalizes a hex string into `#RRGGBB` uppercase form.
  static String normalizeHex(String raw, {String fallback = '#FFEBF3'}) {
    var cleaned = raw.trim().replaceAll('#', '').toUpperCase();
    if (cleaned.length == 3) {
      cleaned = cleaned.split('').map((c) => '$c$c').join();
    } else if (cleaned.length == 8) {
      // Strip leading alpha byte if #AARRGGBB is supplied.
      cleaned = cleaned.substring(2);
    }
    if (!RegExp(r'^[0-9A-F]{6}$').hasMatch(cleaned)) {
      return fallback;
    }
    return '#$cleaned';
  }

  /// Parses `#RRGGBB` into a Flutter [Color].
  static Color parseColor(String hex, {Color fallback = const Color(0xFFFFEBF3)}) {
    final normalized = normalizeHex(hex, fallback: '');
    if (normalized.isEmpty) return fallback;
    final rgb = int.tryParse(normalized.substring(1), radix: 16);
    if (rgb == null) return fallback;
    return Color(0xFF000000 | rgb);
  }

  /// Formats a Flutter [Color] into `#RRGGBB`.
  static String colorToHex(Color color) {
    final rgb = color.toARGB32() & 0x00FFFFFF;
    final hex = rgb.toRadixString(16).padLeft(6, '0').toUpperCase();
    return '#$hex';
  }

  /// Returns true when [hex] is visually dark so light foreground text is needed.
  static bool isDarkHex(String hex) {
    final normalized = normalizeHex(hex);
    final r = int.parse(normalized.substring(1, 3), radix: 16);
    final g = int.parse(normalized.substring(3, 5), radix: 16);
    final b = int.parse(normalized.substring(5, 7), radix: 16);
    return (0.299 * r + 0.587 * g + 0.114 * b) < 140;
  }

  /// Resolves whether foreground text should be light or dark given current theme/backdrop.
  bool resolveUseLightText({required bool systemOrThemeIsDark}) {
    switch (textTone) {
      case WidgetTextTone.light:
        return true;
      case WidgetTextTone.dark:
        return false;
      case WidgetTextTone.auto:
        if (opacity < 45) {
          return systemOrThemeIsDark;
        }
        if (bgMode == WidgetBgMode.custom) {
          return isDarkHex(customColorHex);
        }
        return systemOrThemeIsDark;
    }
  }

  WidgetConfig copyWith({
    WidgetBgMode? bgMode,
    String? customColorHex,
    int? opacity,
    WidgetTextTone? textTone,
  }) {
    return WidgetConfig(
      bgMode: bgMode ?? this.bgMode,
      customColorHex: customColorHex != null
          ? normalizeHex(customColorHex, fallback: this.customColorHex)
          : this.customColorHex,
      opacity: (opacity ?? this.opacity).clamp(0, 100),
      textTone: textTone ?? this.textTone,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is WidgetConfig &&
            other.bgMode == bgMode &&
            other.customColorHex == customColorHex &&
            other.opacity == opacity &&
            other.textTone == textTone;
  }

  @override
  int get hashCode => Object.hash(bgMode, customColorHex, opacity, textTone);
}

/// Persists [WidgetConfig] inside [SharedPreferences] without altering SQLite schema.
class WidgetConfigStore {
  static const String keyBgMode = 'widget_bg_mode';
  static const String keyCustomColorHex = 'widget_custom_color_hex';
  static const String keyOpacity = 'widget_opacity';
  static const String keyTextTone = 'widget_text_tone';

  static Future<WidgetConfig> load([SharedPreferences? prefs]) async {
    final store = prefs ?? await SharedPreferences.getInstance();
    final bgMode = WidgetBgMode.fromStorage(store.getString(keyBgMode));
    final hex = WidgetConfig.normalizeHex(
      store.getString(keyCustomColorHex) ?? '#FFEBF3',
    );
    final opacity = (store.getInt(keyOpacity) ?? 100).clamp(0, 100);
    final textTone = WidgetTextTone.fromStorage(store.getString(keyTextTone));
    return WidgetConfig(
      bgMode: bgMode,
      customColorHex: hex,
      opacity: opacity,
      textTone: textTone,
    );
  }

  static Future<void> save(WidgetConfig config, [SharedPreferences? prefs]) async {
    final store = prefs ?? await SharedPreferences.getInstance();
    final normalized = config.copyWith();
    await store.setString(keyBgMode, normalized.bgMode.name);
    await store.setString(keyCustomColorHex, normalized.customColorHex);
    await store.setInt(keyOpacity, normalized.opacity);
    await store.setString(keyTextTone, normalized.textTone.name);
  }
}
