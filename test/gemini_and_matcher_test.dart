import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memory_vocab/models/chat_message.dart';
import 'package:memory_vocab/models/generated_text.dart';
import 'package:memory_vocab/models/language_pair.dart';
import 'package:memory_vocab/models/word_entry.dart';
import 'package:memory_vocab/services/gemini_live_service.dart';
import 'package:memory_vocab/services/gemini_service.dart';
import 'package:memory_vocab/services/secure_key_service.dart';
import 'package:memory_vocab/utils/answer_matcher.dart';

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options) handler;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options);
}

class _FakeWebSocket extends Stream<dynamic> implements WebSocket {
  final StreamController<dynamic> incoming = StreamController<dynamic>();
  final List<String> sentMessages = [];
  int _readyState = WebSocket.open;
  bool closed = false;
  int? _closeCode;
  String? _closeReason;

  @override
  int get readyState => _readyState;

  @override
  int? get closeCode => _closeCode;

  @override
  String? get closeReason => _closeReason;

  @override
  void add(dynamic data) {
    if (data is String) {
      sentMessages.add(data);
    }
  }

  @override
  Future<void> close([int? code, String? reason]) async {
    _readyState = WebSocket.closed;
    closed = true;
    _closeCode = code;
    _closeReason = reason;
    if (!incoming.isClosed) {
      await incoming.close();
    }
  }

  @override
  StreamSubscription<dynamic> listen(
    void Function(dynamic event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return incoming.stream.listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RecordingAudioPlayer extends LivePcmAudioPlayer {
  final List<String> events = [];
  final List<Uint8List> fedChunks = [];

  @override
  Future<void> start() async {
    events.add('start');
  }

  @override
  Future<void> feed(Uint8List pcmBytes) async {
    events.add('feed:${pcmBytes.length}');
    fedChunks.add(pcmBytes);
  }

  @override
  Future<void> clear() async {
    events.add('clear');
  }

  @override
  Future<void> stop() async {
    events.add('stop');
  }
}

ResponseBody _geminiJsonBody(Map<String, Object?> payload) {
  final envelope = {
    'candidates': [
      {
        'content': {
          'parts': [
            {'text': jsonEncode(payload)},
          ],
        },
        'finishReason': 'STOP',
      },
    ],
  };
  return ResponseBody.fromString(
    jsonEncode(envelope),
    200,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );
}

void main() {
  test('AnswerMatcher normalizes apostrophes, synonyms, and parentheticals', () {
    expect(
      AnswerMatcher.isMatch(userInput: "o'qimoq", expectedAnswer: 'o‘qimoq'),
      isTrue,
    );
    expect(
      AnswerMatcher.isMatch(
        userInput: 'забор',
        expectedAnswer: 'забор, ограда',
      ),
      isTrue,
    );
    expect(
      AnswerMatcher.isMatch(
        userInput: 'стоянка',
        expectedAnswer: 'стоянка (автостоянка)',
      ),
      isTrue,
    );
    expect(
      AnswerMatcher.isMatch(
        userInput: 'ko‘rsatmoq',
        expectedAnswer: '(xizmat) ko‘rsatmoq',
      ),
      isTrue,
    );
    expect(
      AnswerMatcher.isMatch(userInput: 'wrong', expectedAnswer: 'bog‘'),
      isFalse,
    );
  });

  test('GeminiService parses flashcards, generated texts, trilingual chat, and model fallback',
      () async {
    final dio = Dio();
    Map<String, dynamic>? lastChatBody;
    dio.httpClientAdapter = _StubAdapter((options) async {
      final body = options.data as Map<String, dynamic>;
      final genConfig = body['generationConfig'] as Map<String, dynamic>?;
      expect(genConfig?.containsKey('temperature') ?? false, isFalse);
      final promptText = body.toString();

      if (promptText.contains('cards')) {
        return _geminiJsonBody({
          'cards': [
            {
              'word_source': 'crosswalk',
              'word_target': 'piyodalar o‘tish joyi',
              'extra_note': 'Ot',
            },
          ],
        });
      }

      if (promptText.contains('used_words')) {
        return _geminiJsonBody({
          'title': 'Morning Walk',
          'content': 'I walked past the bog‘ near the svetofor.',
          'translation': 'Men svetofor yonidagi bog‘ oldidan o‘tdim.',
          'used_words': [
            {
              'word': 'bog‘',
              'translation': 'сад',
              'matched_forms': ['bog‘'],
            },
          ],
        });
      }

      lastChatBody = body;
      return _geminiJsonBody({
        'english': 'Great job practicing!',
        'russian': 'Отличная практика!',
        'uzbek': 'Mashq qilishda davom eting!',
        'referenced_words': ['bog‘'],
      });
    });

    final service = GeminiService(dio: dio);

    final cards = await service.parseFlashcardsFromText(
      apiKey: 'test-key',
      rawText: 'crosswalk',
      pair: LanguagePair.enUz,
    );
    expect(cards.length, 1);
    expect(cards.first.wordSource, 'crosswalk');
    expect(cards.first.wordTarget, 'piyodalar o‘tish joyi');

    final now = DateTime.now().toUtc();
    final text = await service.generateStudyText(
      apiKey: 'test-key',
      selectedWords: [
        WordEntry(
          deckId: 1,
          sourceLang: 'ru',
          targetLang: 'uz',
          wordSource: 'сад',
          wordTarget: 'bog‘',
          createdAt: now,
          updatedAt: now,
        ),
      ],
      pair: LanguagePair.ruUz,
      textType: GeneratedTextType.shortStory,
      studyLanguageCode: 'uz',
    );
    expect(text.title, 'Morning Walk');
    expect(text.usedWords.first.word, 'bog‘');

    // History beginning with a model message or empty user text must be normalized.
    final chat = await service.sendTutorMessage(
      apiKey: 'test-key',
      history: [
        ChatMessage(
          isUser: false,
          timestamp: now,
          uzbekText: 'Leading model greeting',
        ),
        ChatMessage(
          isUser: true,
          timestamp: now,
          userText: '   ',
        ),
        ChatMessage(
          isUser: true,
          timestamp: now,
          userText: 'Salom',
        ),
      ],
      userMessage: 'Help me practice',
      vocabularyContext: const [],
      activePair: LanguagePair.ruUz,
    );
    expect(chat.english, isNotEmpty);
    expect(chat.russian, isNotEmpty);
    expect(chat.uzbek, isNotEmpty);
    expect(chat.referencedWords, contains('bog‘'));
    final contents = lastChatBody!['contents'] as List;
    expect(contents.first['role'], 'user');
    expect(contents.length, 2);

    // Verify default model is gemini-3.8-flash and automatic fallback works if a model returns unavailable
    final dioFallback = Dio();
    final requestedUrls = <String>[];
    dioFallback.httpClientAdapter = _StubAdapter((options) async {
      requestedUrls.add(options.uri.toString());
      if (requestedUrls.length == 1) {
        return ResponseBody.fromString(
          jsonEncode({
            'error': {
              'message':
                  'This model models/gemini-3.8-flash is not found or deprecated',
            },
          }),
          404,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        );
      }
      return ResponseBody.fromString(
        jsonEncode({
          'candidates': [
            {
              'content': {
                'parts': [
                  {'text': 'OK'},
                ],
              },
              'finishReason': 'STOP',
            },
          ],
        }),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    });
    final fallbackService = GeminiService(dio: dioFallback);
    final okText = await fallbackService.testApiKey('test-key');
    expect(okText, 'OK');
    expect(requestedUrls.first, contains('gemini-3.8-flash'));
    expect(requestedUrls.length, 2);
  });

  test('GeminiService surfaces clear ApiException on missing key or 401',
      () async {
    final dio = Dio();
    dio.httpClientAdapter = _StubAdapter((options) async {
      return ResponseBody.fromString(
        jsonEncode({
          'error': {'message': 'API key not valid'},
        }),
        401,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    });

    final service = GeminiService(dio: dio);

    await expectLater(
      () => service.testApiKey(''),
      throwsA(isA<ApiException>().having((e) => e.isAuthError, 'auth', isTrue)),
    );

    await expectLater(
      () => service.testApiKey('invalid-key'),
      throwsA(
        isA<ApiException>()
            .having((e) => e.statusCode, 'statusCode', 401)
            .having((e) => e.isAuthError, 'auth', isTrue),
      ),
    );
  });

  test('GeminiLiveService sends nested generationConfig, handles interruption via clear, and stops cleanly',
      () async {
    final setupPayload = GeminiLiveService.buildSetupPayload(
      modelName: GeminiLiveService.model,
      systemInstruction: 'Speak Uzbek',
    );
    final setup = setupPayload['setup'] as Map<String, Object?>;
    expect(setup['model'], 'models/gemini-3.8-live');
    expect(setup.containsKey('responseModalities'), isFalse);
    final genConfig = setup['generationConfig'] as Map<String, Object?>;
    expect(genConfig['responseModalities'], ['AUDIO']);
    expect(setup['inputAudioTranscription'], isA<Map>());
    expect(setup['outputAudioTranscription'], isA<Map>());

    final fakeSocket = _FakeWebSocket();
    final player = _RecordingAudioPlayer();
    final inputs = <String>[];
    final outputs = <String>[];
    final errors = <Object>[];
    var turnsCompleted = 0;

    final live = GeminiLiveService(
      apiKey: 'live-key',
      systemInstruction: 'Be concise',
      onInputTranscript: inputs.add,
      onOutputTranscript: outputs.add,
      onTurnComplete: () => turnsCompleted++,
      onError: errors.add,
      socketConnector: (_) async {
        // Simulate server acknowledging setup right after client connects.
        scheduleMicrotask(() {
          fakeSocket.incoming.add(jsonEncode({'setupComplete': {}}));
        });
        return fakeSocket;
      },
      audioPlayer: player,
    );

    await live.start();
    expect(player.events, ['start']);
    expect(fakeSocket.sentMessages.length, 1);
    final sentSetup = jsonDecode(fakeSocket.sentMessages.first) as Map;
    expect(
      sentSetup['setup']['generationConfig']['responseModalities'],
      ['AUDIO'],
    );

    // Send user PCM frame
    live.sendAudio(Uint8List.fromList([1, 2, 3, 4]));
    final sentAudio = jsonDecode(fakeSocket.sentMessages.last) as Map;
    expect(
      sentAudio['realtimeInput']['audio']['mimeType'],
      'audio/pcm;rate=16000',
    );

    // Receive audio chunk, transcripts, and an interruption followed by new audio
    fakeSocket.incoming.add(
      jsonEncode({
        'serverContent': {
          'inputTranscription': {'text': 'Salom'},
          'outputTranscription': {'text': 'Va alaykum'},
          'modelTurn': {
            'parts': [
              {
                'inlineData': {'data': base64Encode([10, 20, 30])},
              },
            ],
          },
        },
      }),
    );
    fakeSocket.incoming.add(
      jsonEncode({
        'serverContent': {'interrupted': true},
      }),
    );
    fakeSocket.incoming.add(
      jsonEncode({
        'serverContent': {
          'outputTranscription': {'text': ' salom'},
          'modelTurn': {
            'parts': [
              {
                'inlineData': {'data': base64Encode([40, 50])},
              },
            ],
          },
          'turnComplete': true,
        },
      }),
    );

    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(inputs, ['Salom']);
    expect(outputs, ['Va alaykum', ' salom']);
    expect(turnsCompleted, 1);
    expect(player.events, ['start', 'feed:3', 'clear', 'feed:2']);

    await live.stop();
    expect(player.events.last, 'stop');
    expect(fakeSocket.closed, isTrue);
    expect(errors, isEmpty);
  });

  test('normalizeApiKey, 400 error discrimination, 429 fallback, and Live fallback',
      () async {
    expect(normalizeApiKey('  "AIzaLive\nKey1"  '), 'AIzaLiveKey1');

    // 400 API_KEY_INVALID vs 400 non-auth payload + 429 model fallback
    final urls = <String>[];
    String? headerKey;
    final dio = Dio();
    dio.httpClientAdapter = _StubAdapter((options) async {
      urls.add(options.uri.toString());
      headerKey = options.headers['x-goog-api-key']?.toString();
      if (urls.length == 1) {
        return ResponseBody.fromString(
          jsonEncode({
            'error': {
              'message': 'API key not valid. Please pass a valid API key.',
              'details': [
                {'reason': 'API_KEY_INVALID'},
              ],
            },
          }),
          400,
          headers: {Headers.contentTypeHeader: ['application/json']},
        );
      }
      if (urls.length == 2) {
        return ResponseBody.fromString(
          jsonEncode({
            'error': {'message': 'Invalid value in field contents'},
          }),
          400,
          headers: {Headers.contentTypeHeader: ['application/json']},
        );
      }
      if (urls.length == 3) {
        return ResponseBody.fromString(
          jsonEncode({
            'error': {'message': 'Quota exceeded for gemini-3.8-flash'},
          }),
          429,
          headers: {Headers.contentTypeHeader: ['application/json']},
        );
      }
      return ResponseBody.fromString(
        jsonEncode({
          'candidates': [
            {
              'content': {
                'parts': [
                  {'text': 'OK'},
                ],
              },
              'finishReason': 'STOP',
            },
          ],
        }),
        200,
        headers: {Headers.contentTypeHeader: ['application/json']},
      );
    });

    final service = GeminiService(dio: dio);
    await expectLater(
      () => service.testApiKey(' "bad\nkey" '),
      throwsA(
        isA<ApiException>()
            .having((e) => e.statusCode, 'statusCode', 400)
            .having((e) => e.isAuthError, 'auth', isTrue),
      ),
    );
    expect(headerKey, 'badkey');

    await expectLater(
      () => service.testApiKey('ok-key'),
      throwsA(
        isA<ApiException>()
            .having((e) => e.statusCode, 'statusCode', 400)
            .having((e) => e.isAuthError, 'auth', isFalse)
            .having((e) => e.message, 'msg', contains('Invalid value')),
      ),
    );

    final okReply = await service.testApiKey('ok-key');
    expect(okReply, 'OK');
    expect(urls[2], contains('gemini-3.8-flash'));
    expect(urls[3], contains('gemini-3.7-flash'));
    expect(service.activeModel, 'gemini-3.7-flash');

    // Live API falls back when primary model closes with model-not-found before setupComplete.
    var connectCount = 0;
    final sentSetupModels = <String>[];
    final firstSocket = _FakeWebSocket();
    final secondSocket = _FakeWebSocket();
    final player = _RecordingAudioPlayer();
    final live = GeminiLiveService(
      apiKey: ' "live-key\n42" ',
      systemInstruction: 'Speak Uzbek',
      onInputTranscript: (_) {},
      onOutputTranscript: (_) {},
      onTurnComplete: () {},
      onError: (_) {},
      socketConnector: (uri) async {
        expect(uri.queryParameters['key'], 'live-key42');
        connectCount++;
        if (connectCount == 1) {
          scheduleMicrotask(() {
            firstSocket.close(
              1008,
              'models/gemini-3.8-live is not found for API version v1beta',
            );
          });
          return firstSocket;
        }
        scheduleMicrotask(() {
          secondSocket.incoming.add(jsonEncode({'setupComplete': {}}));
        });
        return secondSocket;
      },
      audioPlayer: player,
    );

    await live.start();
    expect(connectCount, 2);
    for (final s in [firstSocket, secondSocket]) {
      final setup = jsonDecode(s.sentMessages.first) as Map;
      sentSetupModels.add(setup['setup']['model'] as String);
    }
    expect(sentSetupModels, [
      'models/gemini-3.8-live',
      'models/gemini-3.1-flash-live-preview',
    ]);
    expect(live.activeModel, 'gemini-3.1-flash-live-preview');
    await live.stop();
  });
}
