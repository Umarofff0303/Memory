import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import 'gemini_service.dart';

/// Realtime, bidirectional voice session with Gemini Live API.
///
/// Microphone frames are sent as PCM16 directly from the recorder stream. No
/// recording file is created or uploaded after the user stops speaking.
class GeminiLiveService {
  GeminiLiveService({
    required this.apiKey,
    required this.systemInstruction,
    required this.onInputTranscript,
    required this.onOutputTranscript,
    required this.onTurnComplete,
    required this.onError,
    Future<WebSocket> Function(Uri uri)? socketConnector,
    LivePcmAudioPlayer? audioPlayer,
  }) : _socketConnector = socketConnector ?? _defaultConnect,
       _audioPlayer = audioPlayer ?? LivePcmAudioPlayer.instance;

  static const String model = 'gemini-3.8-live';
  static const String _endpoint =
      'wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContent';

  static Future<WebSocket> _defaultConnect(Uri uri) {
    return WebSocket.connect(uri.toString());
  }

  /// Builds the initial `BidiGenerateContentSetup` JSON payload.
  static Map<String, Object?> buildSetupPayload({
    required String modelName,
    required String systemInstruction,
  }) {
    return {
      'setup': {
        'model': 'models/$modelName',
        'generationConfig': {
          'responseModalities': ['AUDIO'],
        },
        'inputAudioTranscription': {},
        'outputAudioTranscription': {},
        'systemInstruction': {
          'parts': [
            {'text': systemInstruction},
          ],
        },
      },
    };
  }

  final String apiKey;
  final String systemInstruction;
  final ValueChanged<String> onInputTranscript;
  final ValueChanged<String> onOutputTranscript;
  final VoidCallback onTurnComplete;
  final ValueChanged<Object> onError;
  final Future<WebSocket> Function(Uri uri) _socketConnector;
  final LivePcmAudioPlayer _audioPlayer;

  WebSocket? _socket;
  StreamSubscription<dynamic>? _subscription;
  Completer<void>? _setupCompleter;
  bool _stopping = false;
  bool _startCancelled = false;
  bool _terminalErrorReported = false;

  Future<void> start() async {
    final cleanKey = apiKey.trim();
    if (cleanKey.isEmpty) {
      throw const ApiException(
        'Gemini API kaliti kiritilmagan. Sozlamalardan kalitni kiriting.',
        isAuthError: true,
      );
    }

    _startCancelled = false;
    for (var attempt = 0; attempt < 2; attempt++) {
      if (_startCancelled) return;
      _stopping = false;
      _terminalErrorReported = false;
      try {
        await _connectOnce(cleanKey);
        if (_startCancelled) await _tearDownConnection();
        return;
      } on ApiException catch (e) {
        await _tearDownConnection();
        if (_startCancelled) return;
        if (attempt == 0 && (e.isNetworkError || (e.statusCode ?? 0) >= 500)) {
          await Future<void>.delayed(const Duration(milliseconds: 900));
          continue;
        }
        rethrow;
      } on TimeoutException {
        await _tearDownConnection();
        if (_startCancelled) return;
        if (attempt == 0) {
          await Future<void>.delayed(const Duration(milliseconds: 900));
          continue;
        }
        throw const ApiException(
          'Gemini Live ulanishi vaqtida javob bermadi. Internetni tekshirib qayta urinib ko‘ring.',
          isNetworkError: true,
        );
      } on WebSocketException {
        await _tearDownConnection();
        if (_startCancelled) return;
        if (attempt == 0) {
          await Future<void>.delayed(const Duration(milliseconds: 900));
          continue;
        }
        throw const ApiException(
          'Gemini Live ulanmadi. API kalitida Live modelga ruxsat borligini va internetni tekshiring.',
        );
      } catch (e) {
        await _tearDownConnection();
        if (_startCancelled) return;
        final message = e.toString().toLowerCase();
        if (attempt == 0 &&
            (message.contains('503') || message.contains('504'))) {
          await Future<void>.delayed(const Duration(milliseconds: 900));
          continue;
        }
        if (message.contains('400') ||
            message.contains('403') ||
            message.contains('401')) {
          throw const ApiException(
            'Gemini Live ulanmadi. API kaliti yoki Live model ruxsatini tekshiring.',
            isAuthError: true,
          );
        }
        throw const ApiException(
          'Jonli ovozli chatni ochib bo‘lmadi. Internetni va Live model ruxsatini tekshiring.',
          isNetworkError: true,
        );
      }
    }
    throw const ApiException(
      'Gemini Live hozir vaqtincha ishlamayapti. Birozdan keyin qayta urinib ko‘ring.',
      isNetworkError: true,
    );
  }

  Future<void> _connectOnce(String cleanKey) async {
    final uri = Uri.parse(_endpoint)
        .replace(queryParameters: {'key': cleanKey});
    final socket = await _socketConnector(uri)
        .timeout(const Duration(seconds: 20));
    if (_startCancelled) {
      await socket.close(WebSocketStatus.normalClosure, 'Session cancelled');
      return;
    }
    _socket = socket;
    _setupCompleter = Completer<void>();
    _subscription = socket.listen(
      _handleMessage,
      onError: (Object error) {
        const safeError = ApiException(
          'Gemini Live ulanishi uzildi. Internet va API kalitining ruxsatini tekshiring.',
          isNetworkError: true,
        );
        final setupWasComplete = _setupCompleter?.isCompleted ?? true;
        _failSetup(safeError);
        if (setupWasComplete) _reportTerminalError(safeError);
      },
      onDone: () {
        final setupWasComplete = _setupCompleter?.isCompleted ?? true;
        const error = ApiException('Gemini Live ulanishi yopildi.');
        _failSetup(error);
        if (setupWasComplete) _reportTerminalError(error);
      },
      cancelOnError: false,
    );

    socket.add(
      jsonEncode(
        buildSetupPayload(
          modelName: model,
          systemInstruction: systemInstruction,
        ),
      ),
    );

    await _setupCompleter!.future.timeout(const Duration(seconds: 20));
    await _audioPlayer.start();
  }

  void _reportTerminalError(Object error) {
    if (_stopping || _terminalErrorReported) return;
    _terminalErrorReported = true;
    onError(error);
  }

  void sendAudio(Uint8List pcmBytes) {
    final socket = _socket;
    if (socket == null ||
        socket.readyState != WebSocket.open ||
        pcmBytes.isEmpty) {
      return;
    }
    try {
      socket.add(
        jsonEncode({
          'realtimeInput': {
            'audio': {
              'data': base64Encode(pcmBytes),
              'mimeType': 'audio/pcm;rate=16000',
            },
          },
        }),
      );
    } catch (_) {
      _reportTerminalError(
        const ApiException(
          'Gemini Live ulanishi uzildi. Qayta boshlash uchun mikrofonni bosing.',
          isNetworkError: true,
        ),
      );
    }
  }

  void _handleMessage(dynamic event) {
    if (event is! String) return;
    try {
      final decoded = jsonDecode(event);
      if (decoded is! Map) return;
      final setupComplete = decoded['setupComplete'];
      if (setupComplete != null && !(_setupCompleter?.isCompleted ?? true)) {
        _setupCompleter!.complete();
      }

      final serverError = decoded['error'];
      if (serverError is Map) {
        final message = serverError['message']?.toString();
        final error = ApiException(
          message == null || message.isEmpty
              ? 'Gemini Live serverida xatolik yuz berdi.'
              : 'Gemini Live: $message',
          statusCode: int.tryParse(serverError['code']?.toString() ?? ''),
        );
        final setupWasComplete = _setupCompleter?.isCompleted ?? true;
        _failSetup(error);
        if (setupWasComplete) _reportTerminalError(error);
        return;
      }

      final serverContent = decoded['serverContent'];
      if (serverContent is! Map) return;

      final inputTranscript = serverContent['inputTranscription'];
      if (inputTranscript is Map) {
        final text = inputTranscript['text']?.toString() ?? '';
        if (text.isNotEmpty) onInputTranscript(text);
      }

      final outputTranscript = serverContent['outputTranscription'];
      if (outputTranscript is Map) {
        final text = outputTranscript['text']?.toString() ?? '';
        if (text.isNotEmpty) onOutputTranscript(text);
      }

      final modelTurn = serverContent['modelTurn'];
      if (modelTurn is Map && modelTurn['parts'] is List) {
        for (final part in modelTurn['parts'] as List) {
          if (part is! Map) continue;
          final inlineData = part['inlineData'];
          if (inlineData is Map && inlineData['data'] is String) {
            final audio = base64Decode(inlineData['data'] as String);
            unawaited(_audioPlayer.feed(audio));
          }
        }
      }

      if (serverContent['interrupted'] == true) {
        // Flush queued audio without releasing the AudioTrack so the next turn still plays.
        unawaited(_audioPlayer.clear());
      }
      if (serverContent['turnComplete'] == true) onTurnComplete();
    } catch (error) {
      if (!_stopping) {
        onError(const ApiException('Gemini Live javobini o‘qishda xatolik.'));
      }
    }
  }

  void _failSetup(Object error) {
    final completer = _setupCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.completeError(error);
    }
  }

  Future<void> stop() async {
    _startCancelled = true;
    final setup = _setupCompleter;
    if (setup != null && !setup.isCompleted) {
      setup.completeError(
        const ApiException('Gemini Live ulanishi bekor qilindi.'),
      );
    }
    await _tearDownConnection();
  }

  Future<void> _tearDownConnection() async {
    _stopping = true;
    // Stop speaker playback immediately, even if the WebSocket close handshake
    // takes longer than expected (for example while the app is backgrounded).
    await _audioPlayer.stop();
    final socket = _socket;
    _socket = null;
    if (socket != null && socket.readyState == WebSocket.open) {
      try {
        socket.add(
          jsonEncode({
            'realtimeInput': {'audioStreamEnd': true},
          }),
        );
      } catch (_) {}
      try {
        await socket
            .close(WebSocketStatus.normalClosure, 'Session ended')
            .timeout(const Duration(seconds: 2));
      } catch (_) {}
    }
    final subscription = _subscription;
    _subscription = null;
    try {
      await subscription?.cancel();
    } catch (_) {}
  }
}

/// Small Android PCM16 player used for Gemini's native 24 kHz audio chunks.
class LivePcmAudioPlayer {
  LivePcmAudioPlayer({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('memory/live_audio');

  static final LivePcmAudioPlayer instance = LivePcmAudioPlayer();
  final MethodChannel _channel;

  Future<void> start() async {
    try {
      await _channel.invokeMethod<void>('start');
    } on MissingPluginException {
      throw const ApiException(
        'Jonli ovoz ijrosi faqat Android ilovasida ishlaydi.',
      );
    }
  }

  Future<void> feed(Uint8List pcmBytes) async {
    if (pcmBytes.isEmpty) return;
    try {
      await _channel.invokeMethod<void>('feed', pcmBytes);
    } catch (_) {
      // A speaker interruption should not break the live microphone session.
    }
  }

  Future<void> clear() async {
    try {
      await _channel.invokeMethod<void>('clear');
    } catch (_) {}
  }

  Future<void> stop() async {
    try {
      await _channel.invokeMethod<void>('stop');
    } catch (_) {}
  }
}
