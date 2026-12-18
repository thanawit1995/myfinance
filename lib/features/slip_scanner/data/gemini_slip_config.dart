import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Encrypted device-local storage for the user's Gemini API Key and model choice.
/// Never synced to cloud and never logged.
class GeminiSlipConfig {
  static const String _apiKeyStorageKey = 'gemini_slip_api_key_v1';
  static const String _modelPrefKey = 'gemini_slip_model_v1';

  static const String defaultModel = 'gemini-4-hydrogen';
  static const List<String> supportedModels = [
    'gemini-4-hydrogen',
    'gemini-3.5-flash-lite',
    'gemini-3.6-flash',
  ];

  final FlutterSecureStorage _secureStorage;

  const GeminiSlipConfig({FlutterSecureStorage? secureStorage})
      : _secureStorage = secureStorage ?? const FlutterSecureStorage();

  Future<String?> loadApiKey() async {
    try {
      final raw = await _secureStorage.read(key: _apiKeyStorageKey);
      if (raw == null || raw.trim().isEmpty) return null;
      return raw.trim();
    } catch (_) {
      return null;
    }
  }

  Future<bool> hasApiKey() async {
    final key = await loadApiKey();
    return key != null && key.isNotEmpty;
  }

  Future<void> saveApiKey(String apiKey) async {
    final trimmed = apiKey.trim();
    if (trimmed.isEmpty) {
      await clearApiKey();
      return;
    }
    await _secureStorage.write(key: _apiKeyStorageKey, value: trimmed);
  }

  Future<void> clearApiKey() async {
    try {
      await _secureStorage.delete(key: _apiKeyStorageKey);
    } catch (_) {}
  }

  Future<String> loadModel() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_modelPrefKey);
    if (saved != null && supportedModels.contains(saved)) {
      return saved;
    }
    return defaultModel;
  }

  Future<void> saveModel(String model) async {
    final prefs = await SharedPreferences.getInstance();
    final target = supportedModels.contains(model) ? model : defaultModel;
    await prefs.setString(_modelPrefKey, target);
  }
}
