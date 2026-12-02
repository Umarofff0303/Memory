import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Text-to-Speech helper supporting Russian, English, and Uzbek pronunciation.
class SpeechService {
  SpeechService._();

  static final SpeechService instance = SpeechService._();

  final FlutterTts _tts = FlutterTts();
  bool _initialized = false;
  Future<void>? _initializing;
  final Map<String, Future<bool>> _languageChecks = {};
  final ValueNotifier<String?> activeUtteranceId = ValueNotifier<String?>(null);

  Future<void> _ensureInit() {
    if (_initialized) return Future<void>.value();
    return _initializing ??= _initialize();
  }

  Future<void> _initialize() async {
    try {
      await _tts.awaitSpeakCompletion(false);
      await _tts.setSpeechRate(0.47);
      await _tts.setPitch(1.0);
      await _tts.setVolume(1.0);
      _tts.setCompletionHandler(() {
        activeUtteranceId.value = null;
      });
      _tts.setCancelHandler(() {
        activeUtteranceId.value = null;
      });
      _tts.setErrorHandler((_) {
        activeUtteranceId.value = null;
      });
      _initialized = true;
    } on MissingPluginException {
      // Safe no-op in widget tests where platform plugins are unavailable.
    } catch (_) {}
    _initializing = null;
  }

  static String localeForCode(String code) {
    switch (code.trim().toLowerCase()) {
      case 'ru':
        return 'ru-RU';
      case 'en':
        return 'en-US';
      case 'uz':
        return 'uz-UZ';
      default:
        return 'en-US';
    }
  }

  /// Returns false when the device has no voice for this language.
  /// Uzbek deliberately has no Russian/Turkish fallback: those voices produce
  /// misleading pronunciation for Uzbek words.
  Future<bool> canSpeak(String languageCode) {
    final locale = localeForCode(languageCode);
    return _languageChecks.putIfAbsent(locale, () async {
      await _ensureInit();
      try {
        final dynamic available = await _tts.isLanguageAvailable(locale);
        if (available is bool) return available;
        if (available is num) return available >= 0;
        return false;
      } on MissingPluginException {
        return false;
      } catch (_) {
        return false;
      }
    });
  }

  /// Speaks [text] in [languageCode] (`ru`, `en`, or `uz`), toggling off if already speaking [utteranceId].
  Future<void> speak(
    String text, {
    required String languageCode,
    String? utteranceId,
  }) async {
    final clean = text.trim();
    if (clean.isEmpty) return;
    await _ensureInit();

    if (utteranceId != null && activeUtteranceId.value == utteranceId) {
      await stop();
      return;
    }

    try {
      if (!await canSpeak(languageCode)) return;
      await _tts.stop();
      final locale = localeForCode(languageCode);
      final dynamic result = await _tts.setLanguage(locale);
      // Android flutter_tts returns 1 when setLanguage succeeds and 0 when it fails.
      if (result is bool && !result) return;
      if (result is num && result <= 0) return;
      activeUtteranceId.value = utteranceId ?? clean;
      await _tts.speak(clean);
    } on MissingPluginException {
      activeUtteranceId.value = null;
    } catch (_) {
      activeUtteranceId.value = null;
    }
  }

  Future<void> stop() async {
    activeUtteranceId.value = null;
    try {
      await _tts.stop();
    } on MissingPluginException {
      // No-op in tests.
    } catch (_) {}
  }
}
