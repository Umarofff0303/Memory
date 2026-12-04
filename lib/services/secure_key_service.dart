import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Strips accidental whitespace, newlines, and quotes from pasted API keys.
String normalizeApiKey(String? raw) {
  if (raw == null) return '';
  const quoteChars = {'"', "'", '`', '“', '”', '‘', '’'};
  var value = raw.trim();
  while (value.isNotEmpty && quoteChars.contains(value[0])) {
    value = value.substring(1).trimLeft();
  }
  while (value.isNotEmpty && quoteChars.contains(value[value.length - 1])) {
    value = value.substring(0, value.length - 1).trimRight();
  }
  return value.replaceAll(RegExp(r'\s+'), '');
}

/// Persists the user's personal Gemini API key in Android KeyStore-backed storage.
class SecureKeyService {
  SecureKeyService({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(resetOnError: true),
            );

  static const String _geminiApiKeyName = 'gemini_api_key';

  final FlutterSecureStorage _storage;

  Future<String?> getApiKey() async {
    try {
      final value = await _storage.read(key: _geminiApiKeyName);
      final normalized = normalizeApiKey(value);
      if (normalized.isEmpty) return null;
      return normalized;
    } catch (_) {
      try {
        await _storage.delete(key: _geminiApiKeyName);
      } catch (_) {}
      return null;
    }
  }

  Future<void> saveApiKey(String apiKey) async {
    final normalized = normalizeApiKey(apiKey);
    if (normalized.isEmpty) {
      await deleteApiKey();
      return;
    }
    try {
      await _storage.write(key: _geminiApiKeyName, value: normalized);
    } catch (_) {
      // Recover from corrupted Android KeyStore state before retrying.
      try {
        await _storage.delete(key: _geminiApiKeyName);
        await _storage.write(key: _geminiApiKeyName, value: normalized);
      } catch (_) {
        await _storage.deleteAll();
        await _storage.write(key: _geminiApiKeyName, value: normalized);
      }
    }
  }

  Future<void> deleteApiKey() async {
    try {
      await _storage.delete(key: _geminiApiKeyName);
    } catch (_) {}
  }

  Future<bool> hasApiKey() async {
    final key = await getApiKey();
    return key != null && key.isNotEmpty;
  }
}
