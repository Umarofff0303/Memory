import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import 'gemini_service.dart';
import 'secure_key_service.dart';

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
  static const List<String> fallbackModels = [
    'gemini-3.8-live',
    'gemini-3.1-flash-live-preview',
    'gemini-2.5-flash-live-preview',
  ];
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
  String _activeModel = model;
  bool _stopping = false;
  bool _startCancelled = false;
  bool _terminalErrorReported = false;

  String get activeModel => _activeModel;

  Future<void> start() async {
    final cleanKey = normalizeApiKey(apiKey);
    if (cleanKey.isEmpty) {
      throw const ApiException(
        'Gemini API kaliti kiritilmagan. Sozlamalardan kalitni kiriting.',
        isAuthError: true,
      );
    }

    final modelsToTry = <String>[
      _activeModel,
      ...fallbackModels.where((m) => m != _activeModel),
    ];

    _startCancelled = false;
    ApiException? lastError;

    for (var modelIndex = 0; modelIndex < modelsToTry.length; modelIndex++) {
      final liveModel = modelsToTry[modelIndex];
      final attemptsForModel = modelIndex == 0 ? 2 : 1;

      for (var attempt = 0; attempt < attemptsForModel; attempt++) {
        if (_startCancelled) return;
        _stopping = false;
        _terminalErrorReported = false;
        try {
          await _connectOnce(cleanKey, liveModel);
          if (_startCancelled) {
            await _tearDownConnection();
            return;
          }
          _activeModel = liveModel;
          return;
        } on ApiException catch (e) {
          await _tearDownConnection();
          if (_startCancelled) return;
          if (e.isAuthError) rethrow;
          lastError = e;
          if (_isLiveModelUnavailable(e)) {
            break;
          }
          if (attempt == 0 &&
              attemptsForModel > 1 &&
              (e.isNetworkError || (e.statusCode ?? 0) >= 500)) {
            await Future<void>.delayed(const Duration(milliseconds: 900));
            continue;
          }
          if ((e.statusCode ?? 0) >= 500 || e.statusCode == 429) {
            break;
          }
          rethrow;
        } on TimeoutException {
          await _tearDownConnection();
          if (_startCancelled) return;
          if (attempt == 0 && attemptsForModel > 1) {
            await Future<void>.delayed(const Duration(milliseconds: 900));
            continue;
          }
          throw const ApiException(
            'Gemini Live ulanishi vaqtida javob bermadi. Internetni tekshirib qayta urinib ko‘ring.',
            isNetworkError: true,
          );
        } on WebSocketException catch (e) {
          await _tearDownConnection();
          if (_startCancelled) return;
          final detail = e.message.toLowerCase();
          if (_isLiveAuthText(detail)) {
            throw const ApiException(
              'Gemini Live ulanmadi. API kaliti yoki ruxsatini tekshiring.',
              isAuthError: true,
            );
          }
          if (attempt == 0 && attemptsForModel > 1) {
            await Future<void>.delayed(const Duration(milliseconds: 900));
            continue;
          }
          throw ApiException(
            e.message.isNotEmpty
                ? 'Gemini Live ulanmadi: ${e.message}'
                : 'Gemini Live ulanmadi. API kalitida Live modelga ruxsat borligini va internetni tekshiring.',
          );
        } catch (e) {
          await _tearDownConnection();
          if (_startCancelled) return;
          final message = e.toString().toLowerCase();
          if (attempt == 0 &&
              attemptsForModel > 1 &&
              (message.contains('503') || message.contains('504'))) {
            await Future<void>.delayed(const Duration(milliseconds: 900));
            continue;
          }
          if (_isLiveAuthText(message)) {
            throw const ApiException(
              'Gemini Live ulanmadi. API kaliti yoki ruxsatini tekshiring.',
              isAuthError: true,
            );
          }
          if (message.contains('404') || _isLiveModelText(message)) {
            lastError = ApiException(
              'Live model topilmadi ($liveModel): $e',
              statusCode: 404,
            );
            break;
          }
          if (message.contains('400')) {
            throw ApiException(
              'Gemini Live so‘rovi rad etildi (400): $e',
              statusCode: 400,
            );
          }
          throw const ApiException(
            'Jonli ovozli chatni ochib bo‘lmadi. Internetni va Live model ruxsatini tekshiring.',
            isNetworkError: true,
          );
        }
      }
    }

    throw lastError ??
        const ApiException(
          'Gemini Live hozir vaqtincha ishlamayapti. Birozdan keyin qayta urinib ko‘ring.',
          isNetworkError: true,
        );
  }

  static bool _isLiveAuthText(String lower) =>
      lower.contains('401') ||
      lower.contains('403') ||
      lower.contains('api key') ||
      lower.contains('api_key') ||
      lower.contains('permission');

  static bool _isLiveModelText(String lower) =>
      lower.contains('not found') ||
      lower.contains('no longer available') ||
      lower.contains('not supported') ||
      lower.contains('deprecated') ||
      lower.contains('unknown model');

  static bool _isLiveModelUnavailable(ApiException e) {
    if (e.isAuthError) return false;
    final lower = e.message.toLowerCase();
    return e.statusCode == 404 || _isLiveModelText(lower);
  }

  Future<void> _connectOnce(String cleanKey, String liveModel) async {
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
        final safeError = ApiException(
          'Gemini Live ulanishi uzildi: $error',
          isNetworkError: true,
        );
        final setupWasComplete = _setupCompleter?.isCompleted ?? true;
        _failSetup(safeError);
        if (setupWasComplete) _reportTerminalError(safeError);
      },
      onDone: () {
        final setupWasComplete = _setupCompleter?.isCompleted ?? true;
        final reason = (socket.closeReason ?? '').trim();
        final lower = reason.toLowerCase();
        final isAuth = _isLiveAuthText(lower);
        final closeCode = socket.closeCode;
        final isModelReject = !setupWasComplete &&
            !isAuth &&
            (_isLiveModelText(lower) || closeCode == 1008);
        final error = ApiException(
          reason.isNotEmpty
              ? 'Gemini Live yopildi: $reason'
              : 'Gemini Live ulanishi yopildi.',
          statusCode: isModelReject ? 404 : null,
          isAuthError: isAuth,
        );
        _failSetup(error);
        if (setupWasComplete) _reportTerminalError(error);
      },
      cancelOnError: false,
    );

    socket.add(
      jsonEncode(
        buildSetupPayload(
          modelName: liveModel,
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
        final message = serverError['message']?.toString().trim() ?? '';
        final code = int.tryParse(serverError['code']?.toString() ?? '');
        final isAuth = code == 401 ||
            code == 403 ||
            _isLiveAuthText(message.toLowerCase());
        final error = ApiException(
          message.isEmpty
              ? 'Gemini Live serverida xatolik yuz berdi.'
              : 'Gemini Live: $message',
          statusCode: code,
          isAuthError: isAuth,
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
