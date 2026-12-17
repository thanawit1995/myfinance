import 'dart:js_interop';
import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

@JS('navigator.standalone')
external bool? get _navigatorStandalone;

/// Web implementation: reads real CSS env(safe-area-inset-*) via the DOM detector element,
/// with automatic iOS device fallback ONLY when running as an installed Standalone PWA
/// so regular iPhone Safari does not receive redundant top/bottom gaps.
double getWebSafeAreaBottom() {
  try {
    final el = web.document.getElementById('safe-area-detector');
    if (el != null) {
      final style = web.window.getComputedStyle(el);
      final pb = style.paddingBottom;
      if (pb.isNotEmpty) {
        final parsed = double.tryParse(pb.replaceAll('px', '').trim());
        if (parsed != null && parsed > 0) {
          return parsed;
        }
      }
    }
  } catch (_) {}

  // Fallback ONLY for installed iOS Standalone PWAs where env(safe-area-inset-bottom)
  // might lag or report 0 during initial launch.
  if (kIsWeb && _isIosWeb() && _isIosStandalonePwa()) {
    return 34.0;
  }

  return 0.0;
}

double getWebSafeAreaTop() {
  try {
    final el = web.document.getElementById('safe-area-detector');
    if (el != null) {
      final style = web.window.getComputedStyle(el);
      final pt = style.paddingTop;
      if (pt.isNotEmpty) {
        final parsed = double.tryParse(pt.replaceAll('px', '').trim());
        if (parsed != null && parsed > 0) {
          return parsed;
        }
      }
    }
  } catch (_) {}

  // Fallback ONLY for installed iOS Standalone PWAs with notch or Dynamic Island.
  if (kIsWeb && _isIosWeb() && _isIosStandalonePwa()) {
    return 47.0;
  }

  return 0.0;
}

bool _isIosStandalonePwa() {
  try {
    if (web.window.matchMedia('(display-mode: standalone)').matches) {
      return true;
    }
  } catch (_) {}
  try {
    return _navigatorStandalone == true;
  } catch (_) {
    return false;
  }
}

bool _isIosWeb() {
  try {
    final ua = web.window.navigator.userAgent.toLowerCase();
    final isIosDevice = ua.contains('iphone') || ua.contains('ipad') || ua.contains('ipod');
    final isMacTouch = ua.contains('macintosh') && (web.window.navigator.maxTouchPoints > 1);
    return isIosDevice || isMacTouch;
  } catch (_) {
    return false;
  }
}
