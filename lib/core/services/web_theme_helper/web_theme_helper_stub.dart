import 'package:flutter/services.dart';

int? _lastAppliedColorArgb;
bool? _lastAppliedIsDark;

void updateSystemThemeColor(Color color, {required bool isDark}) {
  final argb = color.toARGB32();
  if (_lastAppliedColorArgb == argb && _lastAppliedIsDark == isDark) return;
  _lastAppliedColorArgb = argb;
  _lastAppliedIsDark = isDark;

  SystemChrome.setSystemUIOverlayStyle(
    SystemUiOverlayStyle(
      statusBarColor: color,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: color,
      systemNavigationBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
    ),
  );
}
