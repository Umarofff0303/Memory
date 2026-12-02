import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Persists the user's personal Gemini API key in Android KeyStore-backed storage.
class SecureKeyService {
  SecureKeyService({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(),
            );

  static const String _geminiApiKeyName = 'gemini_api_key';

  final FlutterSecureStorage _storage;

  Future<String?> getApiKey() async {
    try {
      final value = await _storage.read(key: _geminiApiKeyName);
      final trimmed = value?.trim();
      if (trimmed == null || trimmed.isEmpty) return null;
      return trimmed;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveApiKey(String apiKey) async {
    final trimmed = apiKey.trim();
    if (trimmed.isEmpty) {
      await deleteApiKey();
      return;
    }
    await _storage.write(key: _geminiApiKeyName, value: trimmed);
  }

  Future<void> deleteApiKey() async {
    await _storage.delete(key: _geminiApiKeyName);
  }

  Future<bool> hasApiKey() async {
    final key = await getApiKey();
    return key != null && key.isNotEmpty;
  }
}
