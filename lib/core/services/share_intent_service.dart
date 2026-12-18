import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import 'package:flutter/services.dart';

/// Shared image payload received via Android `ACTION_SEND`.
class SharedSlipImage {
  final Uint8List bytes;
  final String mimeType;
  final String? filePath;

  const SharedSlipImage({
    required this.bytes,
    required this.mimeType,
    this.filePath,
  });
}

/// Platform-safe wrapper around the native Android Share-to-OURS MethodChannel.
/// Safely no-ops on Windows Desktop, Web PWA, and unit/widget tests.
class ShareIntentService {
  ShareIntentService._();

  static const MethodChannel _channel =
      MethodChannel('com.myfinance.myfinance/share_intent');

  static final StreamController<SharedSlipImage> _streamController =
      StreamController<SharedSlipImage>.broadcast();

  static bool _initialized = false;

  static Stream<SharedSlipImage> get onSharedImage => _streamController.stream;

  static bool get isSupportedPlatform => !kIsWeb && Platform.isAndroid;

  static void initialize() {
    if (_initialized || !isSupportedPlatform) return;
    _initialized = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onSharedImage') {
        final parsed = await _readFromPlatformMap(call.arguments);
        if (parsed != null) {
          _streamController.add(parsed);
        }
      }
    });
  }

  static Future<SharedSlipImage?> consumeInitialSharedImage() async {
    if (!isSupportedPlatform) return null;
    initialize();
    try {
      final result =
          await _channel.invokeMethod<dynamic>('consumeInitialSharedImage');
      return await _readFromPlatformMap(result);
    } catch (e) {
      debugPrint('ShareIntentService.consumeInitialSharedImage skipped: $e');
      return null;
    }
  }

  static Future<SharedSlipImage?> _readFromPlatformMap(dynamic args) async {
    if (args is! Map) return null;
    final path = args['path']?.toString();
    final mimeType = args['mimeType']?.toString() ?? 'image/jpeg';
    if (path == null || path.isEmpty) return null;

    try {
      final file = File(path);
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      try {
        await file.delete();
      } catch (_) {}
      if (bytes.isEmpty) return null;
      return SharedSlipImage(
        bytes: bytes,
        mimeType: mimeType,
        filePath: path,
      );
    } catch (_) {
      return null;
    }
  }
}
