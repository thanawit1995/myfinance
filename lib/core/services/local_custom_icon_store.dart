import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// Stores user-uploaded custom icons strictly on the local device.
/// Database only keeps a short reference (`local_icon:<id>.png`), so custom
/// photos are NEVER synced to Supabase or duplicated inside Time Machine snapshots.
class LocalCustomIconStore {
  static const String iconPrefix = 'local_icon:';
  static const String _webPrefPrefix = 'local_custom_icon_';
  static const Uuid _uuid = Uuid();

  static final Map<String, Uint8List> _memoryCache = <String, Uint8List>{};

  static bool isLocalIconKey(String? iconName) =>
      iconName != null && iconName.startsWith(iconPrefix);

  static String _fileNameFromKey(String iconKey) =>
      iconKey.substring(iconPrefix.length).trim();

  static Future<Directory> _getIconDir() async {
    final appDir = await getApplicationSupportDirectory();
    final dir = Directory(p.join(appDir.path, 'local_custom_icons'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// Center-crops to square and resizes to [size]x[size] PNG bytes using `dart:ui`.
  static Future<Uint8List> resizeToSquarePng(Uint8List rawBytes, {int size = 160}) async {
    try {
      final codec = await ui.instantiateImageCodec(rawBytes);
      final frame = await codec.getNextFrame();
      final srcImage = frame.image;

      final minSide = (srcImage.width < srcImage.height ? srcImage.width : srcImage.height).toDouble();
      final cropX = (srcImage.width - minSide) / 2.0;
      final cropY = (srcImage.height - minSide) / 2.0;

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      final srcRect = Rect.fromLTWH(cropX, cropY, minSide, minSide);
      final dstRect = Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble());
      canvas.drawImageRect(srcImage, srcRect, dstRect, Paint()..filterQuality = FilterQuality.medium);

      final picture = recorder.endRecording();
      final outImage = await picture.toImage(size, size);
      final byteData = await outImage.toByteData(format: ui.ImageByteFormat.png);

      srcImage.dispose();
      outImage.dispose();
      codec.dispose();

      if (byteData != null) {
        return byteData.buffer.asUint8List();
      }
    } catch (e) {
      debugPrint('[LocalCustomIconStore] Resize fallback: $e');
    }
    return rawBytes;
  }

  /// Saves uploaded bytes strictly locally and returns `'local_icon:<uuid>.png'`.
  static Future<String?> saveCustomIconBytes(Uint8List rawBytes) async {
    try {
      final pngBytes = await resizeToSquarePng(rawBytes);
      final fileName = '${_uuid.v4()}.png';
      final key = '$iconPrefix$fileName';

      if (kIsWeb) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('$_webPrefPrefix$fileName', base64Encode(pngBytes));
      } else {
        final dir = await _getIconDir();
        final file = File(p.join(dir.path, fileName));
        await file.writeAsBytes(pngBytes, flush: true);
      }

      _memoryCache[key] = pngBytes;
      return key;
    } catch (e) {
      debugPrint('[LocalCustomIconStore] Save error: $e');
      return null;
    }
  }

  static Uint8List? getCachedBytes(String iconKey) => _memoryCache[iconKey];

  /// Loads image bytes from local storage into memory cache. Returns null if
  /// not found (e.g. when viewing on another synced device).
  static Future<Uint8List?> loadBytes(String iconKey) async {
    if (!isLocalIconKey(iconKey)) return null;
    final cached = _memoryCache[iconKey];
    if (cached != null) return cached;

    final fileName = _fileNameFromKey(iconKey);
    if (fileName.isEmpty) return null;

    try {
      if (kIsWeb) {
        final prefs = await SharedPreferences.getInstance();
        final b64 = prefs.getString('$_webPrefPrefix$fileName');
        if (b64 == null || b64.isEmpty) return null;
        final bytes = base64Decode(b64);
        _memoryCache[iconKey] = bytes;
        return bytes;
      } else {
        final dir = await _getIconDir();
        final file = File(p.join(dir.path, fileName));
        if (!await file.exists()) return null;
        final bytes = await file.readAsBytes();
        _memoryCache[iconKey] = bytes;
        return bytes;
      }
    } catch (e) {
      debugPrint('[LocalCustomIconStore] Load note ($iconKey): $e');
      return null;
    }
  }
}
