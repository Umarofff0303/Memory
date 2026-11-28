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
  final ValueNotifier<String?> activeUtteranceId = ValueNotifier<String?>(null);

  Future<void> _ensureInit() async {
    if (_initialized) return;
    _initialized = true;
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
    } on MissingPluginException {
      // Safe no-op in widget tests where platform plugins are unavailable.
    } catch (_) {}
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
      await _tts.stop();
      final locale = localeForCode(languageCode);
      final dynamic result = await _tts.setLanguage(locale);
      // On Android, setLanguage returns 0 / -1 / -2 when locale is unavailable.
      if (result is int && result <= 0 && languageCode.toLowerCase() == 'uz') {
        // Fallback smoothly to Turkish/Russian phonology if device lacks uz-UZ TTS.
        final dynamic trResult = await _tts.setLanguage('tr-TR');
        if (trResult is int && trResult <= 0) {
          await _tts.setLanguage('ru-RU');
        }
      }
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
